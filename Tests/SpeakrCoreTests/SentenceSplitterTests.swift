import XCTest
@testable import SpeakrCore

final class SentenceSplitterTests: XCTestCase {

    func testBasicSplit() {
        let s = SentenceSplitter.split("Hello world. How are you? I am fine!")
        XCTAssertEqual(s.map(\.text), ["Hello world.", "How are you?", "I am fine!"])
        XCTAssertEqual(s.map(\.index), [0, 1, 2])
    }

    func testSingleSentence() {
        let s = SentenceSplitter.split("Just one sentence")
        XCTAssertEqual(s.count, 1)
    }

    func testEmpty() {
        XCTAssertTrue(SentenceSplitter.split("  \n ").isEmpty)
    }

    func testDoesNotSplitOnCommonTitles() {
        let s = SentenceSplitter.split("Dr. Smith met Mr. Jones. They talked.")
        XCTAssertEqual(s.count, 2, s.map(\.text).joined(separator: " | "))
    }

    func testParagraphBreaksProduceSeparateSentences() {
        let s = SentenceSplitter.split("Heading without period\n\nBody sentence one. Body two.")
        XCTAssertEqual(s.count, 3, s.map(\.text).joined(separator: " | "))
    }

    func testLongSentenceIsChunked() {
        let long = Array(repeating: "word", count: 200).joined(separator: " ") + "."
        let s = SentenceSplitter.split(long)
        XCTAssertGreaterThan(s.count, 1)
        for sentence in s {
            XCTAssertLessThanOrEqual(sentence.text.count, SentenceSplitter.maxSentenceLength)
        }
    }

    func testLongSentencePrefersClauseBoundaries() {
        let clause = Array(repeating: "alpha", count: 40).joined(separator: " ")
        let long = "\(clause), \(clause), \(clause)."
        let s = SentenceSplitter.split(long)
        XCTAssertGreaterThan(s.count, 1)
        // No chunk should be trivially short (bad split).
        for sentence in s {
            XCTAssertGreaterThan(sentence.text.count, 10)
        }
    }

    func testIndicesAreSequential() {
        let s = SentenceSplitter.split("One. Two. Three. Four. Five.")
        XCTAssertEqual(s.map(\.index), Array(0..<s.count))
    }

    func testEndsParagraphMarksLastSentenceOfEachParagraph() {
        let s = SentenceSplitter.split("First para one. First para two.\n\nSecond para one.")
        XCTAssertEqual(s.count, 3)
        XCTAssertFalse(s[0].endsParagraph)
        XCTAssertTrue(s[1].endsParagraph)
        XCTAssertTrue(s[2].endsParagraph)
    }

    func testSingleParagraphOnlyMarksLastSentence() {
        let s = SentenceSplitter.split("One. Two. Three.")
        XCTAssertEqual(s.filter(\.endsParagraph).count, 1)
        XCTAssertTrue(s.last?.endsParagraph ?? false)
    }
}
