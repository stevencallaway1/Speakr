import Foundation

/// Where a `StructuredReadItem` came from, and what that implies for resume
/// persistence. Only `.file` is durable across app restarts; everything else
/// is either not persisted or persisted only via a content hash (handled by
/// `ResumeStore`, not here).
public enum SourceLocator: Codable, Equatable, Sendable {
    case none
    case file(path: String, bookmark: Data?)
    case transient

    /// Whether this locator's item may be offered a saved resume position.
    public var supportsResume: Bool {
        switch self {
        case .file: return true
        case .none, .transient: return false
        }
    }
}
