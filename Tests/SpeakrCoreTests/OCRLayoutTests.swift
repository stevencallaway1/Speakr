import XCTest
@testable import SpeakrCore

final class OCRLayoutTests: XCTestCase {

    private func box(_ s: String, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat = 14) -> TextBox {
        TextBox(string: s, frame: CGRect(x: x, y: y, width: w, height: h))
    }

    func testTopToBottomOrdering() {
        let boxes = [
            box("Second line", x: 0, y: 30, w: 100),
            box("First line", x: 0, y: 0, w: 100),
            box("Third line", x: 0, y: 60, w: 100),
        ]
        let text = OCRLayout.orderedText(from: boxes)
        XCTAssertEqual(text.components(separatedBy: "\n\n").count, 3)
        XCTAssertLessThan(text.range(of: "First")!.lowerBound, text.range(of: "Second")!.lowerBound)
        XCTAssertLessThan(text.range(of: "Second")!.lowerBound, text.range(of: "Third")!.lowerBound)
    }

    func testSameRowOrderedLeftToRight() {
        let boxes = [
            box("right", x: 200, y: 0, w: 50),
            box("left", x: 0, y: 2, w: 50),
        ]
        let text = OCRLayout.orderedText(from: boxes)
        XCTAssertEqual(text, "left right")
    }

    func testParagraphGapDetection() {
        // Lines 16pt apart = same paragraph; 40pt gap = new paragraph.
        let boxes = [
            box("Para one line one.", x: 0, y: 0, w: 200),
            box("Para one line two.", x: 0, y: 16, w: 200),
            box("Para two starts here.", x: 0, y: 70, w: 200),
        ]
        let text = OCRLayout.orderedText(from: boxes)
        let paras = text.components(separatedBy: "\n\n")
        XCTAssertEqual(paras.count, 2, text)
        XCTAssertTrue(paras[0].contains("line two"))
        XCTAssertTrue(paras[1].contains("Para two"))
    }

    func testTwoColumnLayoutReadsLeftColumnFirst() {
        var boxes: [TextBox] = []
        for i in 0..<6 {
            boxes.append(box("L\(i)", x: 0, y: CGFloat(i) * 20, w: 120))
            boxes.append(box("R\(i)", x: 300, y: CGFloat(i) * 20, w: 120))
        }
        let text = OCRLayout.orderedText(from: boxes)
        XCTAssertLessThan(text.range(of: "L5")!.lowerBound, text.range(of: "R0")!.lowerBound, text)
    }

    func testFullWidthLinesNotSplitIntoColumns() {
        var boxes: [TextBox] = []
        for i in 0..<8 {
            boxes.append(box("Line \(i) spans the whole width of the page", x: 0, y: CGFloat(i) * 20, w: 500))
        }
        let columns = OCRLayout.splitColumns(boxes)
        XCTAssertEqual(columns.count, 1)
    }

    func testEmptyInput() {
        XCTAssertEqual(OCRLayout.orderedText(from: []), "")
    }
}
