import XCTest
@testable import SpeakrCore

final class PlaybackMetricsTests: XCTestCase {

    func testMedianTimeToFirstAudioOdd() {
        var m = PlaybackMetrics()
        [1.0, 3.0, 2.0].forEach { m.recordTimeToFirstAudio($0) }
        XCTAssertEqual(m.medianTimeToFirstAudio, 2.0)
    }

    func testMedianTimeToFirstAudioEven() {
        var m = PlaybackMetrics()
        [1.0, 2.0, 3.0, 4.0].forEach { m.recordTimeToFirstAudio($0) }
        XCTAssertEqual(m.medianTimeToFirstAudio, 2.5)
    }

    func testMedianNilWhenNoSamples() {
        XCTAssertNil(PlaybackMetrics().medianTimeToFirstAudio)
    }

    func testUnderrunCountIncrements() {
        var m = PlaybackMetrics()
        m.recordUnderrun()
        m.recordUnderrun()
        XCTAssertEqual(m.underrunCount, 2)
    }

    func testFallbackCountIncrements() {
        var m = PlaybackMetrics()
        m.recordFallbackToApple()
        XCTAssertEqual(m.neuralToAppleFallbackCount, 1)
    }

    func testExtractorSuccessRateComputed() {
        var m = PlaybackMetrics()
        m.recordExtractorSuccess("window")
        m.recordExtractorSuccess("window")
        m.recordExtractorSuccess("window")
        m.recordExtractorFailure("window")
        XCTAssertEqual(m.successRate(for: "window"), 0.75)
    }

    func testSuccessRateNilWithNoAttempts() {
        XCTAssertNil(PlaybackMetrics().successRate(for: "window"))
    }

    func testSuccessRatePerLabelIsIndependent() {
        var m = PlaybackMetrics()
        m.recordExtractorSuccess("selection")
        m.recordExtractorFailure("window")
        XCTAssertEqual(m.successRate(for: "selection"), 1.0)
        XCTAssertEqual(m.successRate(for: "window"), 0.0)
    }

    func testFirstAttemptSuccessRate() {
        var m = PlaybackMetrics()
        m.recordReadThisInvocation(succeededWithoutChooser: true)
        m.recordReadThisInvocation(succeededWithoutChooser: true)
        m.recordReadThisInvocation(succeededWithoutChooser: false)
        m.recordReadThisInvocation(succeededWithoutChooser: false)
        XCTAssertEqual(m.firstAttemptSuccessRate, 0.5)
    }

    func testFirstAttemptSuccessRateNilWithNoInvocations() {
        XCTAssertNil(PlaybackMetrics().firstAttemptSuccessRate)
    }
}
