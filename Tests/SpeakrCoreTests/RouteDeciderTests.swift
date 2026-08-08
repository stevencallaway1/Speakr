import XCTest
@testable import SpeakrCore

final class RouteDeciderTests: XCTestCase {

    private let high = ExtractionConfidence(score: 0.9)
    private let low = ExtractionConfidence(score: 0.2)

    func testSelectionAlwaysWinsOverEverything() {
        let decision = RouteDecider.decide(
            hasSelection: true, hasDocument: true, windowCandidateConfidences: [high, high, high])
        XCTAssertEqual(decision, .useSelection)
    }

    func testDocumentWinsOverWindowCandidates() {
        let decision = RouteDecider.decide(
            hasSelection: false, hasDocument: true, windowCandidateConfidences: [high])
        XCTAssertEqual(decision, .useDocument)
    }

    func testFocusedCandidatePreferredOverMainAndWindow() {
        // All three high — focused (index 0) should still win by priority order.
        let decision = RouteDecider.decide(
            hasSelection: false, hasDocument: false,
            windowCandidateConfidences: [high, high, high])
        XCTAssertEqual(decision, .useWindowCandidate(index: 0))
    }

    func testFallsThroughToMainContentWhenFocusedIsLow() {
        let decision = RouteDecider.decide(
            hasSelection: false, hasDocument: false,
            windowCandidateConfidences: [low, high, high])
        XCTAssertEqual(decision, .useWindowCandidate(index: 1))
    }

    func testFallsThroughToWindowWhenFocusedAndMainAreLow() {
        let decision = RouteDecider.decide(
            hasSelection: false, hasDocument: false,
            windowCandidateConfidences: [low, low, high])
        XCTAssertEqual(decision, .useWindowCandidate(index: 2))
    }

    func testNeedsChoiceWhenAllLow() {
        let decision = RouteDecider.decide(
            hasSelection: false, hasDocument: false,
            windowCandidateConfidences: [low, low, low])
        XCTAssertEqual(decision, .needsChoice)
    }

    func testNeedsChoiceWithPartialCandidates() {
        let decision = RouteDecider.decide(
            hasSelection: false, hasDocument: false, windowCandidateConfidences: [low])
        XCTAssertEqual(decision, .needsChoice)
    }

    func testNoneWhenNothingAvailable() {
        let decision = RouteDecider.decide(
            hasSelection: false, hasDocument: false, windowCandidateConfidences: [])
        XCTAssertEqual(decision, .none)
    }

    func testHighConfidenceBoundaryIsInclusive() {
        let boundary = ExtractionConfidence(score: ExtractionConfidence.highThreshold)
        let decision = RouteDecider.decide(
            hasSelection: false, hasDocument: false, windowCandidateConfidences: [boundary])
        XCTAssertEqual(decision, .useWindowCandidate(index: 0))
    }
}
