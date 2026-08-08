import Foundation

/// User preferences for how structured content is flattened into speakable
/// text. Applied by `StructuredReadItem.speakableText(_:)`.
public struct SpokenTextPreferences: Codable, Equatable, Sendable {
    public enum URLHandling: String, Codable, Equatable, Hashable, Sendable {
        /// Speak the domain only, e.g. "example.com link" (existing default
        /// behavior, implemented by `TextCleaner.replaceURLs`).
        case domainOnly
        /// Omit URLs entirely.
        case skip
        /// Speak the URL as written.
        case full
    }

    public var includeCodeBlocks: Bool
    public var includeFootnotes: Bool
    public var includeImageDescriptions: Bool
    /// Byline reading is off by default (PRD §8.2).
    public var readBylines: Bool
    public var urlHandling: URLHandling

    public init(includeCodeBlocks: Bool = false,
                includeFootnotes: Bool = true,
                includeImageDescriptions: Bool = false,
                readBylines: Bool = false,
                urlHandling: URLHandling = .domainOnly) {
        self.includeCodeBlocks = includeCodeBlocks
        self.includeFootnotes = includeFootnotes
        self.includeImageDescriptions = includeImageDescriptions
        self.readBylines = readBylines
        self.urlHandling = urlHandling
    }

    public static let `default` = SpokenTextPreferences()
}
