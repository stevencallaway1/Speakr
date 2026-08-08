import Foundation
import SpeakrCore

/// The result of running the "Read This" priority table (PRD §9).
enum RouteOutcome {
    case item(StructuredReadItem)
    case needsChoice([StructuredReadItem])
    /// A high-confidence window read exceeded the automatic character cap;
    /// the caller should offer "Read all" rather than reading immediately.
    case confirmLargeRead(StructuredReadItem)
    case failed(ReadError)
}

/// Implements PRD §9's ordered router: selection first, then (reserved for
/// the future browser companion), then an explicit document, then the
/// window candidates in confidence order, then a chooser as the honest
/// fallback. Never invokes OCR or reads the clipboard on its own.
enum SourceRouter {
    static func route(maxAutomaticWindowCharacters: Int) async -> RouteOutcome {
        guard PermissionManager.accessibilityGranted else {
            return .failed(.accessibilityDenied)
        }

        // 1: explicit selection always wins.
        do {
            if let item = try await SelectionExtractor().extract() {
                return .item(item)
            }
        } catch let error as ReadError {
            if case .protectedContent = error { return .failed(error) }
            // Any other selection-path error (shouldn't normally happen once
            // permission is confirmed) falls through to window candidates.
        } catch {
            // Non-ReadError failures fall through as well.
        }

        // 2 is reserved for the browser companion (Milestone 3).
        // 3 (an explicitly open/imported document) has no ambient "current
        // document" probe in v1 — documents are read via Open File / drag
        // & drop / Services, which bypass the router entirely.

        // 4/5/6: window candidates, in priority order (focused, main, window).
        let windowItems = await WindowExtractor().candidateItems()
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
