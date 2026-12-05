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

    func testBrowserCompanionTakesReadThisInChromiumBrowsers() {
        for browser in ["com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac", "company.thebrowser.Browser"] {
            XCTAssertTrue(RouteDecider.shouldAskBrowserCompanion(
                hasSelection: false, frontmostBundleID: browser, companionConnected: true), browser)
        }
    }

    func testBrowserCompanionFallsThroughOtherwise() {
        // A selection still wins (PRD §9 step 1).
        XCTAssertFalse(RouteDecider.shouldAskBrowserCompanion(
            hasSelection: true, frontmostBundleID: "com.google.Chrome", companionConnected: true))
        // Speakr for Chrome isn't connected (not installed, Chrome closed, or setting off).
        XCTAssertFalse(RouteDecider.shouldAskBrowserCompanion(
            hasSelection: false, frontmostBundleID: "com.google.Chrome", companionConnected: false))
        // Safari and other apps keep the window extractors.
        XCTAssertFalse(RouteDecider.shouldAskBrowserCompanion(
            hasSelection: false, frontmostBundleID: "com.apple.Safari", companionConnected: true))
        XCTAssertFalse(RouteDecider.shouldAskBrowserCompanion(
            hasSelection: false, frontmostBundleID: nil, companionConnected: true))
    }
}
