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
        "AXPopUpButton", "AXMenuButton", "AXTabGroup", "AXOutline", "AXRadioGroup",
    ]

    /// Roles that plausibly represent a page/document's main content area,
    /// used to pick the "Main content" router candidate.
    static let mainContentRoles: Set<String> = [
        "AXWebArea", "AXGroup", "AXScrollArea", "AXTextArea",
    ]

    private static let secureSubrole = "AXSecureTextField"

    static func read(completion: @escaping (Result<String, ReadError>) -> Void) {
        guard PermissionManager.accessibilityGranted else {
            completion(.failure(.accessibilityDenied))
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let result = readSync()
            DispatchQueue.main.async { completion(result) }
        }
    }

    static func readSync() -> Result<String, ReadError> {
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
        return .success(text)
    }

    /// Cheap frame-only lookup of the frontmost window (AppKit coordinates,
    /// bottom-left origin) for the OCR fallback when text extraction fails.
    static func frontWindowFrame() -> CGRect? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var windowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString,
                                            &windowRef) == .success ||
              AXUIElementCopyAttributeValue(axApp, kAXMainWindowAttribute as CFString,
                                            &windowRef) == .success,
              let w = windowRef, CFGetTypeID(w) == AXUIElementGetTypeID() else { return nil }
        let window = unsafeDowncast(w as AnyObject, to: AXUIElement.self)
        guard let cgFrame = frame(of: window),
              let primary = NSScreen.screens.first else { return nil }
        // AX frames are top-left-origin global; convert to AppKit bottom-left.
        return CGRect(x: cgFrame.origin.x,
                      y: primary.frame.maxY - cgFrame.maxY,
                      width: cgFrame.width, height: cgFrame.height)
    }

    // MARK: - Router candidates

    struct WindowCandidate {
        let label: String
        let boxes: [TextBox]

        var text: String { OCRLayout.orderedText(from: boxes) }

        var confidence: ExtractionConfidence {
            let lines = text.components(separatedBy: "\n").flatMap { $0.components(separatedBy: "\n\n") }
            return ConfidenceScorer.score(CandidateStats.from(lines: lines))
        }
    }

    /// Gathers up to three candidates for the router: the focused text
    /// element's subtree, the largest plausible main-content subtree, and
    /// the whole window (today's behavior). Each is independently scored so
    /// the router/chooser can pick or offer the best one.
    static func extractCandidates(for pid: pid_t) -> [WindowCandidate] {
        let axApp = AXUIElementCreateApplication(pid)

        var candidates: [WindowCandidate] = []

        if let focused = focusedElement(in: axApp),
           stringAttribute(focused, kAXSubroleAttribute) != secureSubrole {
            var boxes: [TextBox] = []
            var visited = 0
            collect(element: focused, depth: 0, visited: &visited, boxes: &boxes)
            if !boxes.isEmpty {
                candidates.append(WindowCandidate(label: "Focused text", boxes: boxes))
            }
        }

        guard let window = frontWindow(axApp: axApp) else { return candidates }

        if let main = findMainContentElement(window: window) {
            var boxes: [TextBox] = []
            var visited = 0
            collect(element: main, depth: 0, visited: &visited, boxes: &boxes)
            if !boxes.isEmpty {
                candidates.append(WindowCandidate(label: "Main content", boxes: boxes))
            }
        }

        var windowBoxes: [TextBox] = []
        var visited = 0
        collect(element: window, depth: 0, visited: &visited, boxes: &windowBoxes)
        if windowBoxes.count < 3 {
            usleep(150_000)
            windowBoxes = []
            visited = 0
            collect(element: window, depth: 0, visited: &visited, boxes: &windowBoxes)
        }
        candidates.append(WindowCandidate(label: "Visible window", boxes: windowBoxes))

        return candidates
    }

    private static func focusedElement(in axApp: AXUIElement) -> AXUIElement? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedUIElementAttribute as CFString,
                                            &ref) == .success,
              let value = ref, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(value as AnyObject, to: AXUIElement.self)
    }

    private static func frontWindow(axApp: AXUIElement) -> AXUIElement? {
        var windowRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString,
                                         &windowRef) == .success,
           let w = windowRef, CFGetTypeID(w) == AXUIElementGetTypeID() {
            return unsafeDowncast(w as AnyObject, to: AXUIElement.self)
        }
        if AXUIElementCopyAttributeValue(axApp, kAXMainWindowAttribute as CFString,
                                         &windowRef) == .success,
           let w = windowRef, CFGetTypeID(w) == AXUIElementGetTypeID() {
            return unsafeDowncast(w as AnyObject, to: AXUIElement.self)
        }
        return nil
    }

    /// Finds the descendant with a plausible "main content" role that has
    /// the largest amount of collectable text beneath it — a cheap proxy for
    /// "the reading pane" versus sidebars, toolbars, and chrome.
    private static func findMainContentElement(window: AXUIElement) -> AXUIElement? {
        var best: (element: AXUIElement, size: Int)?
        var outerVisited = 0

        func visit(_ element: AXUIElement, depth: Int) {
            guard depth < maxDepth, outerVisited < maxNodes else { return }
            outerVisited += 1
            let role = stringAttribute(element, kAXRoleAttribute) ?? ""
            if skipRoles.contains(role) { return }

            if mainContentRoles.contains(role) {
                var boxes: [TextBox] = []
                var innerVisited = 0
                collect(element: element, depth: 0, visited: &innerVisited, boxes: &boxes)
                let size = boxes.reduce(0) { $0 + $1.string.count }
                if size > (best?.size ?? 0) {
                    best = (element, size)
                }
            }

            var childrenRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString,
                                                &childrenRef) == .success,
                  let children = childrenRef as? [AXUIElement] else { return }
            for child in children { visit(child, depth: depth + 1) }
        }

        visit(window, depth: 0)
        return best?.element
    }

    // MARK: - Traversal

    private static func collect(element: AXUIElement, depth: Int,
                                visited: inout Int, boxes: inout [TextBox]) {
        guard depth < maxDepth, visited < maxNodes else { return }
        visited += 1

        let role = stringAttribute(element, kAXRoleAttribute) ?? ""
        if skipRoles.contains(role) { return }
        if stringAttribute(element, kAXSubroleAttribute) == secureSubrole { return }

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

/// Exposes `WindowReader`'s three candidates to the router as
/// `StructuredReadItem`s, each with its own confidence score.
struct WindowExtractor: Extractor {
    let version = "window-2"

    /// The router's preferred single item (highest-confidence candidate),
    /// or nil if nothing accessible was found.
    func extract() async throws -> StructuredReadItem? {
        guard PermissionManager.accessibilityGranted else {
            throw ReadError.accessibilityDenied
        }
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let items = await candidateItems(for: app)
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
            throw ReadError.readingTargetChanged
        }
        return items.max { $0.confidence.score < $1.confidence.score }
    }

    /// All candidates, in the router's priority order: focused text first,
    /// then main content, then the whole window.
    func candidateItems(for app: NSRunningApplication) async -> [StructuredReadItem] {
        let pid = app.processIdentifier
        let appName = app.localizedName
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let candidates = WindowReader.extractCandidates(for: pid)
                let items: [StructuredReadItem] = candidates.compactMap { candidate in
                    let text = candidate.text
                    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                    let paragraphs = text.components(separatedBy: "\n\n")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    return StructuredReadItem(
                        sourceType: .window,
                        title: appName ?? candidate.label,
                        siteOrApp: appName,
                        blocks: paragraphs.map(ReadBlock.paragraph),
                        confidence: candidate.confidence,
                        locator: .transient,
                        privacy: .normal,
                        extractorVersion: self.version)
                }
                continuation.resume(returning: items)
            }
        }
    }
}
