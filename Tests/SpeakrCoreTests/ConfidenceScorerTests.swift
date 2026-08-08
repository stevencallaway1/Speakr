import XCTest
@testable import SpeakrCore

final class ConfidenceScorerTests: XCTestCase {

    func testArticleShapedContentIsHighConfidence() {
        let paragraphs = (0..<8).map { i in
            "This is paragraph number \(i) and it contains a reasonably long run of ordinary prose sentences."
        }
        let stats = CandidateStats.from(lines: paragraphs)
        let confidence = ConfidenceScorer.score(stats)
        XCTAssertTrue(confidence.isHigh, "expected high confidence, got \(confidence.score)")
    }

    func testNavHeavyContentIsLowConfidence() {
        let navLabels = ["Home", "About", "Contact", "Home", "About", "Contact", "Home", "Sign In", "Sign In"]
        let stats = CandidateStats.from(lines: navLabels)
        let confidence = ConfidenceScorer.score(stats)
        XCTAssertFalse(confidence.isHigh, "expected low confidence, got \(confidence.score)")
    }

    func testEmptyContentIsZeroConfidence() {
        let stats = CandidateStats.from(lines: [])
        let confidence = ConfidenceScorer.score(stats)
        XCTAssertEqual(confidence.score, 0)
        XCTAssertFalse(confidence.isHigh)
    }

    func testVeryShortContentIsLowConfidence() {
        let stats = CandidateStats.from(lines: ["Hi there."])
        let confidence = ConfidenceScorer.score(stats)
        XCTAssertFalse(confidence.isHigh)
    }

    func testDominantBlockBoostsConfidence() {
        let lines = ["Nav", "Menu"] + [String(repeating: "This is the main article body. ", count: 40)]
        let stats = CandidateStats.from(lines: lines)
        let confidence = ConfidenceScorer.score(stats)
        XCTAssertTrue(confidence.reasons.contains("one dominant block of content"))
    }

    func testRepeatedLinesPenalized() {
        let lines = Array(repeating: "Subscribe to our newsletter today", count: 5) +
            ["A single unique long sentence that is not repeated anywhere else in this text."]
        let stats = CandidateStats.from(lines: lines)
        let confidence = ConfidenceScorer.score(stats)
        XCTAssertTrue(confidence.reasons.contains("repeated lines"))
    }

    func testCertainConfidenceIsAlwaysHigh() {
        XCTAssertTrue(ExtractionConfidence.certain.isHigh)
        XCTAssertEqual(ExtractionConfidence.certain.score, 1.0)
    }

    func testScoreClampedToUnitRange() {
        let over = ExtractionConfidence(score: 5.0)
        let under = ExtractionConfidence(score: -5.0)
        XCTAssertEqual(over.score, 1.0)
        XCTAssertEqual(under.score, 0.0)
    }

    func testShortLineRatioComputedCorrectly() {
        let stats = CandidateStats.from(lines: ["short", "also short", String(repeating: "x", count: 40)])
        XCTAssertEqual(stats.shortLineRatio, 2.0 / 3.0, accuracy: 0.0001)
    }

    func testBlankLinesIgnoredInStats() {
        let stats = CandidateStats.from(lines: ["", "  ", "Real content here that is long enough."])
        XCTAssertEqual(stats.blockCount, 1)
    }
}
