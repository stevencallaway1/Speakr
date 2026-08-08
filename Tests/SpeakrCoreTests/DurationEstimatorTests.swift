import XCTest
@testable import SpeakrCore

final class DurationEstimatorTests: XCTestCase {

    func testEstimateScalesWithWordCount() {
        let short = DurationEstimator.estimate(text: "one two three")
        let long = DurationEstimator.estimate(text: String(repeating: "word ", count: 300))
        XCTAssertGreaterThan(long, short)
    }

    func testEstimateIsMonotonicallyDecreasingWithSpeed() {
        let text = String(repeating: "word ", count: 200)
        let slow = DurationEstimator.estimate(text: text, speed: 0.5)
        let normal = DurationEstimator.estimate(text: text, speed: 1.0)
        let fast = DurationEstimator.estimate(text: text, speed: 2.0)
        XCTAssertGreaterThan(slow, normal)
        XCTAssertGreaterThan(normal, fast)
    }

    func testEstimateUsesEngineSpecificWPM() {
        let text = String(repeating: "word ", count: 200)
        let kokoro = DurationEstimator.estimate(text: text, engine: "Kokoro")
        let apple = DurationEstimator.estimate(text: text, engine: "Apple")
        XCTAssertNotEqual(kokoro, apple)
    }

    func testUnknownEngineFallsBackToDefault() {
        let text = String(repeating: "word ", count: 200)
        let unknown = DurationEstimator.estimate(text: text, engine: "SomeFutureEngine")
        let noEngine = DurationEstimator.estimate(text: text, engine: nil)
        XCTAssertEqual(unknown, noEngine, accuracy: 0.0001)
    }

    func testEmptyTextProducesNonNegativeDuration() {
        XCTAssertGreaterThanOrEqual(DurationEstimator.estimate(text: ""), 0)
    }

    func testRefineUsesActualPace() {
        let refined = DurationEstimator.refine(estimate: 100, actualSoFar: 30, fractionPlayed: 0.5)
        XCTAssertEqual(refined, 60, accuracy: 0.0001)
    }

    func testRefineReturnsOriginalWithNoData() {
        let refined = DurationEstimator.refine(estimate: 100, actualSoFar: 0, fractionPlayed: 0)
        XCTAssertEqual(refined, 100)
    }

    func testRefineClampsFractionAboveOne() {
        let refined = DurationEstimator.refine(estimate: 100, actualSoFar: 50, fractionPlayed: 1.5)
        XCTAssertEqual(refined, 50, accuracy: 0.0001)
    }
}
