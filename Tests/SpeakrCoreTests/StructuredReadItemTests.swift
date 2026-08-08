import XCTest
@testable import SpeakrCore

final class StructuredReadItemTests: XCTestCase {

    private func item(title: String = "My Article",
                      author: String? = "Jane Doe",
                      blocks: [ReadBlock]) -> StructuredReadItem {
        StructuredReadItem(
            sourceType: .file, title: title, author: author,
            blocks: blocks, confidence: .certain, extractorVersion: "test-1")
    }

    func testTitlePrefixedInSpeakableText() {
        let i = item(blocks: [.paragraph("Body text.")])
        let text = i.speakableText()
        XCTAssertTrue(text.hasPrefix("My Article"))
        XCTAssertTrue(text.contains("Body text."))
    }

    func testEmptyTitleNotPrefixed() {
        let i = item(title: "", blocks: [.paragraph("Body text.")])
        let text = i.speakableText()
        XCTAssertEqual(text, "Body text.")
    }

    func testBylineOffByDefault() {
        let i = item(blocks: [.paragraph("Body.")])
        XCTAssertFalse(i.speakableText().contains("Jane Doe"))
    }

    func testBylineIncludedWhenEnabled() {
        let i = item(blocks: [.paragraph("Body.")])
        var prefs = SpokenTextPreferences.default
        prefs.readBylines = true
        XCTAssertTrue(i.speakableText(prefs).contains("Jane Doe"))
    }

    func testNoBylineWhenAuthorMissing() {
        let i = item(author: nil, blocks: [.paragraph("Body.")])
        var prefs = SpokenTextPreferences.default
        prefs.readBylines = true
        XCTAssertFalse(i.speakableText(prefs).contains("By "))
    }

    func testHeadingBecomesParagraphBreakNotMarkup() {
        let i = item(blocks: [.heading("Chapter One", level: 2), .paragraph("It begins.")])
        let text = i.speakableText()
        XCTAssertFalse(text.contains("#"))
        XCTAssertFalse(text.lowercased().contains("heading"))
        XCTAssertTrue(text.contains("Chapter One"))
        XCTAssertTrue(text.contains("\n\nChapter One\n\n") || text.hasPrefix("Chapter One"))
    }

    func testPauseBlockProducesNoTextButKeepsBreak() {
        let i = item(title: "", blocks: [
            .paragraph("First."), ReadBlock(kind: .pause, text: ""), .paragraph("Second."),
        ])
        let text = i.speakableText()
        XCTAssertFalse(text.contains("pause"))
        XCTAssertTrue(text.contains("First."))
        XCTAssertTrue(text.contains("Second."))
    }

    func testCodeBlockExcludedByDefault() {
        let i = item(title: "", blocks: [.paragraph("Before."), ReadBlock(kind: .code, text: "let x = 1"), .paragraph("After.")])
        let text = i.speakableText()
        XCTAssertFalse(text.contains("let x = 1"))
    }

    func testCodeBlockIncludedWhenEnabled() {
        let i = item(title: "", blocks: [ReadBlock(kind: .code, text: "let x = 1")])
        var prefs = SpokenTextPreferences.default
        prefs.includeCodeBlocks = true
        XCTAssertTrue(i.speakableText(prefs).contains("let x = 1"))
    }

    func testFootnoteIncludedByDefault() {
        let i = item(title: "", blocks: [ReadBlock(kind: .footnote, text: "See appendix.")])
        XCTAssertTrue(i.speakableText().contains("See appendix."))
    }

    func testFootnoteExcludedWhenDisabled() {
        let i = item(title: "", blocks: [ReadBlock(kind: .footnote, text: "See appendix.")])
        var prefs = SpokenTextPreferences.default
        prefs.includeFootnotes = false
        XCTAssertFalse(i.speakableText(prefs).contains("See appendix."))
    }

    func testImageDescriptionExcludedByDefault() {
        let i = item(title: "", blocks: [ReadBlock(kind: .imageDescription, text: "A red bicycle.")])
        XCTAssertFalse(i.speakableText().contains("A red bicycle."))
    }

    func testImageDescriptionIncludedWhenEnabled() {
        let i = item(title: "", blocks: [ReadBlock(kind: .imageDescription, text: "A red bicycle.")])
        var prefs = SpokenTextPreferences.default
        prefs.includeImageDescriptions = true
        XCTAssertTrue(i.speakableText(prefs).contains("A red bicycle."))
    }

    func testEmptyBlocksIgnored() {
        let i = item(title: "", blocks: [.paragraph("  "), .paragraph("Real content.")])
        let text = i.speakableText()
        XCTAssertEqual(text, "Real content.")
    }

    func testPreviewTextTruncates() {
        let long = String(repeating: "word ", count: 100)
        let i = item(title: "", blocks: [.paragraph(long)])
        let preview = i.previewText(maxChars: 20)
        XCTAssertLessThanOrEqual(preview.count, 21) // + ellipsis
        XCTAssertTrue(preview.hasSuffix("…"))
    }

    func testPreviewTextNoTruncationWhenShort() {
        let i = item(title: "", blocks: [.paragraph("Short.")])
        XCTAssertEqual(i.previewText(maxChars: 200), "Short.")
    }

    func testTotalCharacterCount() {
        let i = item(title: "", blocks: [.paragraph("abc"), .paragraph("de")])
        XCTAssertEqual(i.totalCharacterCount, 5)
    }

    func testSourceLocatorResumeSupport() {
        XCTAssertTrue(SourceLocator.file(path: "/x", bookmark: nil).supportsResume)
        XCTAssertFalse(SourceLocator.transient.supportsResume)
        XCTAssertFalse(SourceLocator.none.supportsResume)
    }

    func testPrivacyClassRules() {
        XCTAssertTrue(PrivacyClass.normal.allowsResume)
        XCTAssertFalse(PrivacyClass.transient.allowsResume)
        XCTAssertFalse(PrivacyClass.sensitive.allowsResume)
        XCTAssertTrue(PrivacyClass.transient.allowsPreview)
        XCTAssertFalse(PrivacyClass.sensitive.allowsPreview)
    }
}
