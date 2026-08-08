import Foundation

/// The common output of every extractor (selection, window, document, OCR).
/// Downstream playback still works on plain text — `speakableText(_:)` is the
/// single bridge from structured blocks to the existing
/// `TextCleaner` → `SentenceSplitter` pipeline.
public struct StructuredReadItem: Sendable {
    public let id: UUID
    public let sourceType: ReadOrigin
    public let title: String
    public let author: String?
    public let siteOrApp: String?
    public let language: String?
    public let blocks: [ReadBlock]
    public let confidence: ExtractionConfidence
    public let warnings: [String]
    public let locator: SourceLocator
    public let privacy: PrivacyClass
    public let extractorVersion: String
    /// Total pages/chapters, when the source format has that concept (PDF
    /// today). Paired with `structuralUnitLabel` to show "Page 4 of 20"
    /// instead of a raw sentence count.
    public let totalStructuralUnits: Int?
    public let structuralUnitLabel: String?

    public init(id: UUID = UUID(),
                sourceType: ReadOrigin,
                title: String,
                author: String? = nil,
                siteOrApp: String? = nil,
                language: String? = nil,
                blocks: [ReadBlock],
                confidence: ExtractionConfidence,
                warnings: [String] = [],
                locator: SourceLocator = .none,
                privacy: PrivacyClass = .normal,
                extractorVersion: String,
                totalStructuralUnits: Int? = nil,
                structuralUnitLabel: String? = nil) {
        self.id = id
        self.sourceType = sourceType
        self.title = title
        self.author = author
        self.siteOrApp = siteOrApp
        self.language = language
        self.blocks = blocks
        self.confidence = confidence
        self.warnings = warnings
        self.locator = locator
        self.privacy = privacy
        self.extractorVersion = extractorVersion
        self.totalStructuralUnits = totalStructuralUnits
        self.structuralUnitLabel = structuralUnitLabel
    }

    /// Total spoken-relevant character count, ignoring preferences — used for
    /// duration estimation and confidence stats.
    public var totalCharacterCount: Int {
        blocks.reduce(0) { $0 + $1.text.count }
    }

    /// Flatten blocks into plain text for the existing speech pipeline,
    /// honoring the user's content preferences. Headings and pauses become
    /// paragraph breaks, never spoken markup.
    public func speakableText(_ prefs: SpokenTextPreferences = .default) -> String {
        var paragraphs: [String] = []

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty {
            paragraphs.append(trimmedTitle)
        }
        if prefs.readBylines, let author, !author.isEmpty {
            paragraphs.append("By \(author)")
        }

        for block in blocks {
            switch block.kind {
            case .code:
                guard prefs.includeCodeBlocks else { continue }
                paragraphs.append(block.text)
            case .footnote:
                guard prefs.includeFootnotes else { continue }
                paragraphs.append(block.text)
            case .imageDescription:
                guard prefs.includeImageDescriptions else { continue }
                paragraphs.append(block.text)
            case .pause:
                continue // represented purely as a paragraph break below
            case .title, .heading, .paragraph, .listItem, .quote, .tableCell, .caption:
                let text = block.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                paragraphs.append(text)
            }
        }

        return paragraphs.joined(separator: "\n\n")
    }

    /// A short, content-bounded preview for choosers and diagnostics.
    public func previewText(maxChars: Int = 200) -> String {
        let text = speakableText()
        guard text.count > maxChars else { return text }
        let cutIndex = text.index(text.startIndex, offsetBy: maxChars)
        return String(text[..<cutIndex]).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }
}
