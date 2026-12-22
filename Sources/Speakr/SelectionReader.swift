import Foundation
import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SpeakrCore
import os.log

/// Extracts the current selection from any app: Accessibility first, then a
/// clipboard-preserving synthetic ⌘C as a fallback for apps with poor AX
/// support (some Electron apps, terminals, PDF viewers).
enum SelectionReader {
    private static let log = Logger(subsystem: "com.speakr.app", category: "selection")

    /// Runs off the main thread; completion on main.
    static func read(completion: @escaping (Result<String, ReadError>) -> Void) {
        guard PermissionManager.accessibilityGranted else {
            completion(.failure(.accessibilityDenied))
            return
        }
        guard let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier else {
            completion(.failure(.readingTargetChanged))
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            if let element = focusedElement() {
                var pid: pid_t = 0
                guard AXUIElementGetPid(element, &pid) == .success, pid == frontmostPID else {
                    DispatchQueue.main.async { completion(.failure(.readingTargetChanged)) }
                    return
                }
                if isSecure(element) {
                    DispatchQueue.main.async { completion(.failure(.protectedContent)) }
                    return
                }
                if let text = readViaAX(element), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    DispatchQueue.main.async {
                        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == frontmostPID else {
                            completion(.failure(.readingTargetChanged))
                            return
                        }
                        completion(.success(text))
                    }
                    return
                }
            }
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == frontmostPID else {
                DispatchQueue.main.async { completion(.failure(.readingTargetChanged)) }
                return
            }
            readViaClipboard(from: frontmostPID) { text in
                DispatchQueue.main.async {
                    if NSWorkspace.shared.frontmostApplication?.processIdentifier != frontmostPID {
                        completion(.failure(.readingTargetChanged))
                    } else if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        completion(.success(text))
                    } else {
                        completion(.failure(.emptySelection))
                    }
                }
            }
        }
    }

    /// True when the focused element is a secure text field (password entry).
    /// Speakr must never read or persist content near such fields.
    static func isFocusedElementSecure() -> Bool {
        guard let element = focusedElement() else { return false }
        return isSecure(element)
    }

    private static func isSecure(_ element: AXUIElement) -> Bool {
        var subroleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString,
                                            &subroleRef) == .success,
              let subrole = subroleRef as? String else {
            return false
        }
        return subrole == "AXSecureTextField"
    }

    // MARK: - AX path

    private static func focusedElement() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString,
                                            &focusedRef) == .success,
              let focused = focusedRef, CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            return nil
        }
        return unsafeDowncast(focused as AnyObject, to: AXUIElement.self)
    }

    private static func readViaAX(_ element: AXUIElement) -> String? {
        var selectedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString,
                                         &selectedRef) == .success,
           let text = selectedRef as? String, !text.isEmpty {
            return text
        }

        // Some editors only expose the range + string-for-range.
        var rangeRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString,
                                         &rangeRef) == .success,
           let rangeValue = rangeRef, CFGetTypeID(rangeValue) == AXValueGetTypeID() {
            let axValue = unsafeDowncast(rangeValue as AnyObject, to: AXValue.self)
            var range = CFRange()
            if AXValueGetValue(axValue, .cfRange, &range), range.length > 0 {
                var stringRef: CFTypeRef?
                if AXUIElementCopyParameterizedAttributeValue(
                    element, kAXStringForRangeParameterizedAttribute as CFString,
                    axValue, &stringRef) == .success,
                   let text = stringRef as? String, !text.isEmpty {
                    return text
                }
            }
        }
        return nil
    }

    // MARK: - Clipboard fallback

    /// Copies via synthetic ⌘C, reads the pasteboard, restores prior contents.
    /// Never logs or retains what it reads.
    private static func readViaClipboard(from pid: pid_t, completion: @escaping (String?) -> Void) {
        let pasteboard = NSPasteboard.general
        let changeCountBefore = pasteboard.changeCount
        let savedItems = pasteboard.pasteboardItems?.map { item -> [NSPasteboard.PasteboardType: Data] in
            var copy: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) { copy[type] = data }
            }
            return copy
        } ?? []
        guard pasteboard.changeCount == changeCountBefore,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              !isFocusedElementSecure() else {
            completion(nil)
            return
        }
        sendCmdC(to: pid)

        // Poll for the pasteboard change, up to 600 ms.
        let deadline = Date().addingTimeInterval(0.6)
        func poll() {
            let changeCount = pasteboard.changeCount
            if changeCount != changeCountBefore {
                // A later, unrelated copy wins over the saved snapshot.
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                    completion(nil)
                    return
                }
                let text = pasteboard.string(forType: .string)
                guard pasteboard.changeCount == changeCount else {
                    completion(nil)
                    return
                }
                restore(pasteboard: pasteboard, items: savedItems)
                completion(text)
            } else if Date() > deadline {
                completion(nil) // nothing copied; clipboard untouched
            } else {
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) { poll() }
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.08) { poll() }
    }

    private static func sendCmdC(to pid: pid_t) {
        let source = CGEventSource(stateID: .combinedSessionState)
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: true)
        keyDown?.flags = .maskCommand
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: false)
        keyUp?.flags = .maskCommand
        keyDown?.postToPid(pid)
        keyUp?.postToPid(pid)
    }

    private static func restore(pasteboard: NSPasteboard,
                                items: [[NSPasteboard.PasteboardType: Data]]) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }
        let restored = items.map { dict -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in dict { item.setData(data, forType: type) }
            return item
        }
        pasteboard.writeObjects(restored)
    }
}

/// Wraps `SelectionReader` as a `StructuredReadItem` source. Selection is
/// always explicit user intent (PRD principle 3), so confidence is certain.
struct SelectionExtractor: Extractor {
    let version = "selection-1"

    /// Returns nil (not an error) when there is no non-empty selection, so
    /// the router can fall through to the next candidate.
    func extract() async throws -> StructuredReadItem? {
        try await withCheckedThrowingContinuation { continuation in
            SelectionReader.read { result in
                switch result {
                case .success(let text):
                    let paragraphs = text
                        .components(separatedBy: "\n\n")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    let blocks = paragraphs.isEmpty
                        ? [ReadBlock.paragraph(text.trimmingCharacters(in: .whitespacesAndNewlines))]
                        : paragraphs.map(ReadBlock.paragraph)
                    let item = StructuredReadItem(
                        sourceType: .selection,
                        title: "Selection",
                        blocks: blocks,
                        confidence: .certain,
                        locator: .transient,
                        privacy: .normal,
                        extractorVersion: version)
                    continuation.resume(returning: item)
                case .failure(.emptySelection):
                    continuation.resume(returning: nil)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

enum ReadError: LocalizedError {
    case accessibilityDenied
    case screenRecordingDenied
    case emptySelection
    case readingTargetChanged
    case noWindowText
    case noOCRText
    case captureFailed
    case protectedContent

    var errorDescription: String? {
        switch self {
        case .accessibilityDenied:
            return "Speakr needs Accessibility permission to read text"
        case .screenRecordingDenied:
            return "Speakr needs Screen Recording permission for OCR"
        case .emptySelection:
            return "No text selected"
        case .readingTargetChanged:
            return "The active app changed. Select text and try again."
        case .noWindowText:
            return "Couldn't find readable text in this window"
        case .noOCRText:
            return "No text found in that area"
        case .captureFailed:
            return "Screen capture failed"
        case .protectedContent:
            return "This app does not allow Speakr to capture this content"
        }
    }
}
