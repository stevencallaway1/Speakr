import XCTest
@testable import SpeakrCore

final class SentenceTimelineTests: XCTestCase {

    private func makeTimeline(_ durations: [TimeInterval]) -> SentenceTimeline {
        var t = SentenceTimeline()
        for (i, d) in durations.enumerated() { t.setDuration(d, at: i) }
        return t
    }

    func testTimeOfIndexZeroIsZero() {
        let t = makeTimeline([5, 5, 5])
        XCTAssertEqual(t.time(ofIndex: 0), 0)
    }

    func testTimeOfIndexIsCumulative() {
        let t = makeTimeline([5, 3, 4])
        XCTAssertEqual(t.time(ofIndex: 2), 8)
    }

    func testTotalDuration() {
        let t = makeTimeline([5, 3, 4])
        XCTAssertEqual(t.totalDuration, 12)
    }

    func testIndexAtTimeFindsCorrectSentence() {
        let t = makeTimeline([5, 5, 5]) // [0,5) -> 0, [5,10) -> 1, [10,15) -> 2
        XCTAssertEqual(t.index(atTime: 0), 0)
        XCTAssertEqual(t.index(atTime: 4.9), 0)
        XCTAssertEqual(t.index(atTime: 5.1), 1)
        XCTAssertEqual(t.index(atTime: 12), 2)
    }

    func testIndexAtTimeBeyondEndClampsToLast() {
        let t = makeTimeline([5, 5, 5])
        XCTAssertEqual(t.index(atTime: 999), 2)
    }

    func testSeekForwardMovesAheadByDelta() {
        let t = makeTimeline([5, 5, 5, 5])
        XCTAssertEqual(t.seek(from: 0, by: 15), 3)
    }

    func testSeekBackwardMovesBackByDelta() {
        let t = makeTimeline([5, 5, 5, 5])
        XCTAssertEqual(t.seek(from: 3, by: -15), 0)
    }

    func testSeekClampsAtStart() {
        let t = makeTimeline([5, 5, 5])
        XCTAssertEqual(t.seek(from: 0, by: -100), 0)
    }

    func testSeekClampsAtEnd() {
        let t = makeTimeline([5, 5, 5])
        XCTAssertEqual(t.seek(from: 2, by: 100), 2)
    }

    func testEmptyTimelineSeekIsSafe() {
        let t = SentenceTimeline()
        XCTAssertEqual(t.seek(from: 0, by: 15), 0)
        XCTAssertEqual(t.index(atTime: 5), 0)
        XCTAssertEqual(t.time(ofIndex: 5), 0)
    }

    func testSetDurationPadsGaps() {
        var t = SentenceTimeline()
        t.setDuration(3, at: 2)
        XCTAssertEqual(t.durations, [0, 0, 3])
    }

    func testSetDurationOverwritesExisting() {
        var t = SentenceTimeline()
        t.setDuration(3, at: 0)
        t.setDuration(7, at: 0)
        XCTAssertEqual(t.durations, [7])
    }
}
