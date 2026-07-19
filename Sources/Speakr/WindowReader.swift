import Foundation
import AppKit
import ApplicationServices
import SpeakrCore
import os.log

/// Extracts readable text from the frontmost window by traversing its
/// Accessibility tree, then ordering the collected fragments geometrically
/// (top-to-bottom, left-to-right) via OCRLayout.
enum WindowReader {
    private static let log = Logger(subsystem: "com.speakr.app", category: "window")

    static let maxDepth = 24
    static let maxNodes = 4000
    /// Below this many characters we consider extraction failed (caller may
    /// offer OCR of the window instead).
    static let minUsefulLength = 40

    static let textRoles: Set<String> = [
        "AXStaticText", "AXTextArea", "AXTextField", "AXLink", "AXHeading",
    ]
    static let skipRoles: Set<String> = [
        "AXMenuBar", "AXMenu", "AXToolbar", "AXScrollBar", "AXGrowArea",
        "AXPopUpButton", "AXMenuButton",
    ]

    struct WindowText {
        let text: String
        /// Window frame in AppKit screen coordinates, for the OCR fallback.
        let windowFrame: CGRect?
    }

    static func read(completion: @escaping (Result<WindowText, ReadError>) -> Void) {
        guard PermissionManager.accessibilityGranted else {
            completion(.failure(.accessibilityDenied))
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let result = readSync()
            DispatchQueue.main.async { completion(result) }
        }
    }

    static func readSync() -> Result<WindowText, ReadError> {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return .failure(.noWindowText)
        }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var windowRef: CFTypeRef?
        var window: AXUIElement?
        if AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString,
                                         &windowRef) == .success,
           let w = windowRef, CFGetTypeID(w) == AXUIElementGetTypeID() {
            window = unsafeDowncast(w as AnyObject, to: AXUIElement.self)
        } else if AXUIElementCopyAttributeValue(axApp, kAXMainWindowAttribute as CFString,
                                                &windowRef) == .success,
                  let w = windowRef, CFGetTypeID(w) == AXUIElementGetTypeID() {
            window = unsafeDowncast(w as AnyObject, to: AXUIElement.self)
        }
        guard let window else { return .failure(.noWindowText) }

        let windowFrame = frame(of: window)
        var boxes: [TextBox] = []
        var visited = 0
        collect(element: window, depth: 0, visited: &visited, boxes: &boxes)

        // Chrome sometimes exposes its web area only after a first AX query
        // activates accessibility; retry once.
        if boxes.count < 3 {
            usleep(150_000)
            boxes = []
            visited = 0
            collect(element: window, depth: 0, visited: &visited, boxes: &boxes)
        }

        let text = OCRLayout.orderedText(from: boxes)
        guard text.count >= minUsefulLength else {
            return .failure(.noWindowText)
        }
        return .success(WindowText(text: text, windowFrame: windowFrame))
    }

    // MARK: - Traversal

    private static func collect(element: AXUIElement, depth: Int,
                                visited: inout Int, boxes: inout [TextBox]) {
        guard depth < maxDepth, visited < maxNodes else { return }
        visited += 1

        let role = stringAttribute(element, kAXRoleAttribute) ?? ""
        if skipRoles.contains(role) { return }

        if textRoles.contains(role) {
            let value = stringAttribute(element, kAXValueAttribute)
                ?? stringAttribute(element, kAXTitleAttribute)
            if let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let f = frame(of: element), f.width > 1, f.height > 1 {
                // AX frames are top-left-origin global coordinates, which is
                // exactly what OCRLayout expects (y grows downward).
                boxes.append(TextBox(string: value, frame: f))
            }
            // Text roles rarely nest more text; don't recurse into them.
            return
        }

        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString,
                                            &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement] else { return }
        for child in children {
            collect(element: child, depth: depth + 1, visited: &visited, boxes: &boxes)
        }
    }

    private static func stringAttribute(_ element: AXUIElement, _ attribute: String) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success else {
            return nil
        }
        return ref as? String
    }

    /// Frame in top-left-origin global (CG) coordinates.
    private static func frame(of element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posValue = posRef, CFGetTypeID(posValue) == AXValueGetTypeID(),
              let sizeValue = sizeRef, CFGetTypeID(sizeValue) == AXValueGetTypeID() else {
            return nil
        }
        var point = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(unsafeDowncast(posValue as AnyObject, to: AXValue.self), .cgPoint, &point)
        AXValueGetValue(unsafeDowncast(sizeValue as AnyObject, to: AXValue.self), .cgSize, &size)
        return CGRect(origin: point, size: size)
    }
}
