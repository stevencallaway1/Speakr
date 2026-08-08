import XCTest
@testable import SpeakrCore

final class TextCleanerTests: XCTestCase {

    func testCollapsesWhitespace() {
        XCTAssertEqual(TextCleaner.clean("Hello   world\t !"), "Hello world !")
    }

    func testStripsZeroWidthCharacters() {
        XCTAssertEqual(TextCleaner.clean("He\u{200B}llo\u{FEFF} there"), "Hello there")
    }

    func testReplacesURLsWithDomain() {
        let out = TextCleaner.clean("Read https://www.example.com/a/very/long?path=1 now.")
        XCTAssertEqual(out, "Read example.com link now.")
    }

    func testURLHandlingSkipOmitsURL() {
        let out = TextCleaner.clean("Read https://example.com/page now.",
                                    options: .init(urlHandling: .skip))
        XCTAssertEqual(out, "Read now.")
    }

    func testURLHandlingFullKeepsURL() {
        let out = TextCleaner.clean("Read https://example.com/page now.",
                                    options: .init(urlHandling: .full))
        XCTAssertEqual(out, "Read https://example.com/page now.")
    }

    func testReplacesBareWWWURL() {
        let out = TextCleaner.clean("See www.apple.com today")
        XCTAssertTrue(out.contains("apple.com link"), out)
    }

    func testStripsMarkdownHeadings() {
        XCTAssertEqual(TextCleaner.clean("## Title\nBody text."), "Title\nBody text.")
    }

    func testCodeFenceSkipped() {
        let out = TextCleaner.clean("Before.\n```\nlet x = 1\n```\nAfter.")
        XCTAssertTrue(out.contains("Code block skipped"), out)
        XCTAssertFalse(out.contains("let x"), out)
    }

    func testExpandsAbbreviations() {
        let out = TextCleaner.clean("Use fruit, e.g. apples. This helps, i.e. a lot.")
        XCTAssertTrue(out.contains("for example apples"), out)
        XCTAssertTrue(out.contains("that is a lot"), out)
    }

    func testEmojiRunCollapsed() {
        let out = TextCleaner.clean("Great job 🎉🎉🎉🎉 team")
        XCTAssertEqual(out.filter { "🎉".contains($0) }.count, 1, out)
    }

    func testJoinsHardWrappedLines() {
        let out = TextCleaner.clean("This sentence was wrapped\nacross two lines.")
        XCTAssertEqual(out, "This sentence was wrapped across two lines.")
    }

    func testPreservesParagraphBreaks() {
        let out = TextCleaner.clean("First paragraph.\n\nSecond paragraph.")
        XCTAssertEqual(out, "First paragraph.\n\nSecond paragraph.")
    }

    func testDedupeRepeatedNavLabels() {
        let input = "Home\nStory begins here.\nHome\nMore story.\nHome\nEnd."
        let out = TextCleaner.clean(input, options: .init(dedupeRepeatedLines: true))
        let occurrences = out.components(separatedBy: "Home").count - 1
        XCTAssertEqual(occurrences, 1, out)
        XCTAssertTrue(out.contains("Story begins here."))
    }

    func testDedupeKeepsLongLines() {
        let line = "This long sentence appears multiple times in the document body."
        let input = Array(repeating: line, count: 4).joined(separator: "\n")
        let out = TextCleaner.clean(input, options: .init(dedupeRepeatedLines: true))
        XCTAssertGreaterThan(out.components(separatedBy: "appears multiple").count - 1, 1)
    }

    func testBulletMarkersRemoved() {
        let out = TextCleaner.clean("• First item.\n• Second item.")
        XCTAssertEqual(out, "First item.\nSecond item.")
    }

    func testEmptyInput() {
        XCTAssertEqual(TextCleaner.clean("   \n  "), "")
    }
}
