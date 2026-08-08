import XCTest
@testable import SpeakrCore

final class StructuralPositionTests: XCTestCase {

    func testFirstSentenceIsUnitOne() {
        XCTAssertEqual(StructuralPosition.estimate(currentIndex: 0, sentenceCount: 100, totalUnits: 20), 1)
    }

    func testLastSentenceIsLastUnit() {
        XCTAssertEqual(StructuralPosition.estimate(currentIndex: 99, sentenceCount: 100, totalUnits: 20), 20)
    }

    func testMidpointIsRoughlyHalfway() {
        XCTAssertEqual(StructuralPosition.estimate(currentIndex: 50, sentenceCount: 100, totalUnits: 20), 11)
    }

    func testZeroTotalUnitsReturnsNil() {
        XCTAssertNil(StructuralPosition.estimate(currentIndex: 0, sentenceCount: 100, totalUnits: 0))
    }

    func testZeroSentenceCountReturnsNil() {
        XCTAssertNil(StructuralPosition.estimate(currentIndex: 0, sentenceCount: 0, totalUnits: 20))
    }

    func testOutOfBoundsIndexClamped() {
        XCTAssertEqual(StructuralPosition.estimate(currentIndex: 500, sentenceCount: 100, totalUnits: 20), 20)
    }
}
