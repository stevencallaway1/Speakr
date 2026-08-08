import Foundation

/// The semantic role of one unit of extracted content. Lets speech
/// preferences (skip code, skip footnotes, ...) apply without re-extracting.
public enum BlockKind: String, Codable, Equatable, Sendable {
    case title
    case heading
    case paragraph
    case listItem
    case quote
    case code
    case tableCell
    case imageDescription
    case footnote
    case caption
    case pause
}

/// One extracted unit of content, in reading order.
public struct ReadBlock: Codable, Equatable, Sendable {
    public let kind: BlockKind
    public let text: String
    /// 1...6, only meaningful when `kind == .heading`.
    public let headingLevel: Int?

    public init(kind: BlockKind, text: String, headingLevel: Int? = nil) {
        self.kind = kind
        self.text = text
        self.headingLevel = headingLevel
    }

    public static func paragraph(_ text: String) -> ReadBlock {
        ReadBlock(kind: .paragraph, text: text)
    }

    public static func heading(_ text: String, level: Int = 1) -> ReadBlock {
        ReadBlock(kind: .heading, text: text, headingLevel: level)
    }
}
