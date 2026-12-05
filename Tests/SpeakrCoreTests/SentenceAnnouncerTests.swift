import XCTest
@testable import SpeakrCore

final class SentenceAnnouncerTests: XCTestCase {
    func testAnnouncesEachSentenceOnceWithItsDuration() {
        var a = SentenceAnnouncer()
        XCTAssertEqual(a.announce(index: 0, duration: 1.2345), .init(index: 0, durationMs: 1235))
        XCTAssertNil(a.announce(index: 0, duration: 1.2345))
        XCTAssertEqual(a.announce(index: 1, duration: 0.8), .init(index: 1, durationMs: 800))
    }

    func testReannouncesWhenTheDurationArrivesLate() {
        var a = SentenceAnnouncer()
        XCTAssertEqual(a.announce(index: 3, duration: nil), .init(index: 3, durationMs: nil))
        XCTAssertNil(a.announce(index: 3, duration: nil))
        XCTAssertNil(a.announce(index: 3, duration: 0))
        XCTAssertEqual(a.announce(index: 3, duration: 2), .init(index: 3, durationMs: 2000))
        XCTAssertNil(a.announce(index: 3, duration: 2))
    }

    func testResetAllowsTheSameSentenceAgainAfterASeek() {
        var a = SentenceAnnouncer()
        _ = a.announce(index: 2, duration: 1)
        a.reset()
        XCTAssertEqual(a.announce(index: 2, duration: 1), .init(index: 2, durationMs: 1000))
    }
}
