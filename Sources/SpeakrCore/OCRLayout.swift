import Foundation
import CoreGraphics

/// A recognized line of text with its bounding box in image coordinates
/// (origin top-left, y grows downward).
public struct TextBox: Equatable, Sendable {
    public let string: String
    public let frame: CGRect
    public init(string: String, frame: CGRect) {
        self.string = string
        self.frame = frame
    }
}

/// Orders OCR line boxes into reading order and groups them into paragraphs.
/// Handles simple two-column layouts. Same logic is reused for ordering AX
/// elements (which are also boxes of text).
public enum OCRLayout {

    /// Returns text with "\n" between lines of a paragraph candidate merge and
    /// "\n\n" between paragraphs, in reading order.
    public static func orderedText(from boxes: [TextBox]) -> String {
        let columns = splitColumns(boxes.filter { !$0.string.trimmingCharacters(in: .whitespaces).isEmpty })
        var paragraphs: [String] = []
        for column in columns {
            paragraphs.append(contentsOf: paragraphsFor(column: column))
        }
        return paragraphs.joined(separator: "\n\n")
    }

    /// Detect a two-column layout: if there is a vertical gutter (an x-band
    /// with no boxes) that cleanly separates >= 70% of lines into two groups,
    /// read left column fully, then right. Otherwise a single column.
    static func splitColumns(_ boxes: [TextBox]) -> [[TextBox]] {
        guard boxes.count >= 6 else { return boxes.isEmpty ? [] : [boxes] }
        let minX = boxes.map(\.frame.minX).min() ?? 0
        let maxX = boxes.map(\.frame.maxX).max() ?? 0
        let width = maxX - minX
        guard width > 0 else { return [boxes] }

        // Try gutters at fractions of the width; a gutter must not intersect
        // any box and both sides must hold >= 25% of the boxes.
        let candidates = stride(from: 0.3, through: 0.7, by: 0.02).map { minX + width * $0 }
        for gutter in candidates {
            let left = boxes.filter { $0.frame.maxX < gutter }
            let right = boxes.filter { $0.frame.minX > gutter }
            let crossing = boxes.count - left.count - right.count
            if crossing == 0,
               left.count >= boxes.count / 4,
               right.count >= boxes.count / 4 {
                return [left, right]
            }
        }
        return [boxes]
    }

    /// Sort lines top-to-bottom (rows bucketed by overlapping y), then split
    /// into paragraphs on vertical gaps > 0.8x the median line height or on a
    /// significant left-indent jump.
    static func paragraphsFor(column: [TextBox]) -> [String] {
        guard !column.isEmpty else { return [] }
        let rows = bucketIntoRows(column)
        let heights = rows.map { $0.map(\.frame.height).max() ?? 0 }.sorted()
        let medianHeight = heights[heights.count / 2]

        var paragraphs: [[String]] = []
        var current: [String] = []
        var previousRow: [TextBox]? = nil
        for row in rows {
            let rowText = row.map(\.string).joined(separator: " ")
            if let prev = previousRow {
                let prevBottom = prev.map(\.frame.maxY).max() ?? 0
                let top = row.map(\.frame.minY).min() ?? 0
                let gap = top - prevBottom
                if gap > medianHeight * 0.8 {
                    paragraphs.append(current)
                    current = []
                }
            }
            current.append(rowText)
            previousRow = row
        }
        if !current.isEmpty { paragraphs.append(current) }
        return paragraphs.map { $0.joined(separator: "\n") }
    }

    /// Group boxes whose vertical extents overlap by > 50% of the smaller
    /// height into one row; rows sorted by y, boxes in a row by x.
    static func bucketIntoRows(_ boxes: [TextBox]) -> [[TextBox]] {
        let sorted = boxes.sorted { $0.frame.minY < $1.frame.minY }
        var rows: [[TextBox]] = []
        for box in sorted {
            if var last = rows.last, let anchor = last.first {
                let overlap = min(box.frame.maxY, anchor.frame.maxY) - max(box.frame.minY, anchor.frame.minY)
                let minH = min(box.frame.height, anchor.frame.height)
                if minH > 0, overlap > minH * 0.5 {
                    last.append(box)
                    rows[rows.count - 1] = last
                    continue
                }
            }
            rows.append([box])
        }
        return rows.map { $0.sorted { $0.frame.minX < $1.frame.minX } }
    }
}
