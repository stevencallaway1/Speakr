import Foundation

/// How sensitive a `StructuredReadItem`'s content is, driving whether it may
/// be resumed, previewed, or persisted in any form.
public enum PrivacyClass: String, Codable, Equatable, Sendable {
    /// Ordinary content; normal resume/preview rules apply.
    case normal
    /// Not meaningfully persistable (window/region/clipboard reads) — never
    /// written to disk, but safe to preview transiently in a chooser.
    case transient
    /// Adjacent to or containing protected content (secure fields, private
    /// browsing). Never persisted, never previewed, never resumed.
    case sensitive

    public var allowsResume: Bool { self == .normal }
    public var allowsPreview: Bool { self != .sensitive }
}
