import AppKit
import SpeakrCore

/// The result of running the "Read This" priority table (PRD §9).
enum RouteOutcome {
    case item(StructuredReadItem)
    case needsChoice([StructuredReadItem])
    /// A high-confidence window read exceeded the automatic character cap;
    /// the caller should offer "Read all" rather than reading immediately.
    case confirmLargeRead(StructuredReadItem)
    /// Speakr for Chrome took the request and is reading the page in place.
    case handledByBrowserCompanion
    case failed(ReadError)
}

/// Implements PRD §9's ordered router: selection first, then the browser
/// companion (Speakr for Chrome reads the page in place), then an explicit
/// document, then the window candidates in confidence order, then a chooser
/// as the honest fallback. Never invokes OCR or reads the clipboard on its own.
enum SourceRouter {
    static func route(maxAutomaticWindowCharacters: Int,
                      browserCompanion: BrowserBridge? = nil) async -> RouteOutcome {
        guard PermissionManager.accessibilityGranted else {
            return .failed(.accessibilityDenied)
        }

        guard let app = NSWorkspace.shared.frontmostApplication else {
            return .failed(.readingTargetChanged)
        }

        // 1: explicit selection always wins.
        do {
            if let item = try await SelectionExtractor().extract() {
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
                    return .failed(.readingTargetChanged)
                }
                return .item(item)
            }
        } catch let error as ReadError {
            switch error {
            case .protectedContent, .accessibilityDenied, .readingTargetChanged:
                return .failed(error)
            default:
                break
            }
        } catch {
            // Non-ReadError failures fall through as well.
        }

        // 2: Chrome (or another Chromium browser) in front with Speakr for
        // Chrome connected: the extension reads the page with highlighting.
        // If it can't (no reply, or it can't access the tab), fall through.
        if let browserCompanion {
            let connected = await browserCompanion.isExtensionConnected
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
                return .failed(.readingTargetChanged)
            }
            if RouteDecider.shouldAskBrowserCompanion(hasSelection: false, frontmostBundleID: app.bundleIdentifier,
                                                      companionConnected: connected),
               await browserCompanion.requestReadPage() {
                return .handledByBrowserCompanion
            }
        }

        // 3 (an explicitly open/imported document) has no ambient "current
        // document" probe in v1 — documents are read via Open File / drag
        // & drop / Services, which bypass the router entirely.

        // 4/5/6: window candidates, in priority order (focused, main, window).
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
            return .failed(.readingTargetChanged)
        }
        let windowItems = await WindowExtractor().candidateItems(for: app)
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
            return .failed(.readingTargetChanged)
        }
        guard !windowItems.isEmpty else {
            return .failed(.noWindowText)
        }
        let confidences = windowItems.map(\.confidence)
        let decision = RouteDecider.decide(
            hasSelection: false, hasDocument: false, windowCandidateConfidences: confidences)

        switch decision {
        case .useWindowCandidate(let index):
            let item = windowItems[index]
            if item.totalCharacterCount > maxAutomaticWindowCharacters {
                return .confirmLargeRead(item)
            }
            return .item(item)
        case .needsChoice:
            return .needsChoice(windowItems)
        case .none:
            return .failed(.noWindowText)
        case .useSelection, .useDocument:
            // Unreachable: selection/document are excluded from this call.
            return .failed(.noWindowText)
        }
    }
}
