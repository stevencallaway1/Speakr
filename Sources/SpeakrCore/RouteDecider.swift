import Foundation

/// Pure priority-table logic for `SourceRouter` (PRD §9). Kept separate from
/// the AX/OCR plumbing so the ordering itself is fully unit-testable.
public enum RouteDecision: Equatable {
    /// Use the explicit selection.
    case useSelection
    /// Use the already-imported document.
    case useDocument
    /// Use the window candidate at this index in the array that was passed
    /// to `decide`, in priority order (focused text, then main content,
    /// then whole window).
    case useWindowCandidate(index: Int)
    /// Nothing was confident enough; offer the candidates in a chooser.
    case needsChoice
    /// No selection, no document, and no window candidates at all.
    case none
}

public enum RouteDecider {
    /// `windowCandidateConfidences` must already be in router priority order:
    /// [focused text, main content, whole window] (some may be absent).
    public static func decide(hasSelection: Bool,
                              hasDocument: Bool,
                              windowCandidateConfidences: [ExtractionConfidence]) -> RouteDecision {
        if hasSelection { return .useSelection }
        if hasDocument { return .useDocument }
        if let index = windowCandidateConfidences.firstIndex(where: { $0.isHigh }) {
            return .useWindowCandidate(index: index)
        }
        return windowCandidateConfidences.isEmpty ? .none : .needsChoice
    }

    /// Step 2 of the router: with no selection, a Chromium browser in front
    /// and Speakr for Chrome connected, Read This goes to the in-page reader
    /// (which highlights as it reads) instead of capturing the window.
    public static func shouldAskBrowserCompanion(hasSelection: Bool,
                                                 frontmostBundleID: String?,
                                                 companionConnected: Bool) -> Bool {
        guard !hasSelection, companionConnected, let frontmostBundleID else { return false }
        return chromiumBrowserBundleIDs.contains(frontmostBundleID)
    }

    /// Browsers Speakr for Chrome runs in.
    public static let chromiumBrowserBundleIDs: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary",
        "org.chromium.Chromium", "com.brave.Browser", "com.microsoft.edgemac", "company.thebrowser.Browser",
        "com.vivaldi.Vivaldi",
    ]
}
