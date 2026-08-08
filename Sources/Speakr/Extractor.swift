import Foundation
import SpeakrCore

/// A source of `StructuredReadItem`s. Each extractor decides for itself
/// whether it applies to the current context; returning `nil` means "not
/// applicable here", distinct from throwing, which means "applicable but
/// failed".
protocol Extractor {
    var version: String { get }
    func extract() async throws -> StructuredReadItem?
}

/// One scored candidate a router or chooser can offer. Carries the raw
/// `[TextBox]` alongside the item so a chooser preview or diagnostic can
/// recompute stats without re-extracting.
struct RouteCandidate {
    let item: StructuredReadItem
    let label: String
}
