import Foundation

/// How confident an extractor is that it found the content the user meant to
/// read. Reasons are short, content-free labels — safe to log.
public struct ExtractionConfidence: Codable, Equatable, Sendable {
    public let score: Double        // 0...1
    public let reasons: [String]

    public init(score: Double, reasons: [String] = []) {
        self.score = min(max(score, 0), 1)
        self.reasons = reasons
    }

    /// Below this, the router should offer a chooser instead of reading
    /// automatically.
    public static let highThreshold = 0.65

    public var isHigh: Bool { score >= Self.highThreshold }

    /// Always-confident extraction (an explicit user selection).
    public static let certain = ExtractionConfidence(score: 1.0, reasons: ["explicit selection"])
}

/// Shape-only statistics about a candidate block of extracted text, used to
/// score confidence without ever inspecting the content itself.
public struct CandidateStats: Sendable {
    public let characterCount: Int
    public let blockCount: Int
    /// Fraction of lines under ~25 characters — a smell for nav/menu labels.
    public let shortLineRatio: Double
    /// Fraction of lines that are exact duplicates of another line.
    public let repeatedLineRatio: Double
    /// Character share of the single largest block versus the whole.
    public let largestBlockShare: Double
    public let averageWordsPerBlock: Double

    public init(characterCount: Int, blockCount: Int, shortLineRatio: Double,
                repeatedLineRatio: Double, largestBlockShare: Double,
                averageWordsPerBlock: Double) {
        self.characterCount = characterCount
        self.blockCount = blockCount
        self.shortLineRatio = shortLineRatio
        self.repeatedLineRatio = repeatedLineRatio
        self.largestBlockShare = largestBlockShare
        self.averageWordsPerBlock = averageWordsPerBlock
    }

    /// Derive stats directly from ordered block text (paragraphs/lines,
    /// already newline-joined) — the common case for window/OCR candidates.
    public static func from(lines: [String]) -> CandidateStats {
        let nonEmpty = lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let characterCount = nonEmpty.reduce(0) { $0 + $1.count }
        let blockCount = nonEmpty.count
        let shortCount = nonEmpty.filter { $0.count < 25 }.count
        var counts: [String: Int] = [:]
        for line in nonEmpty { counts[line, default: 0] += 1 }
        let repeatedCount = nonEmpty.filter { (counts[$0] ?? 0) > 1 }.count
        let largest = nonEmpty.map(\.count).max() ?? 0
        let totalWords = nonEmpty.reduce(0) { $0 + $1.split(separator: " ").count }

        return CandidateStats(
            characterCount: characterCount,
            blockCount: blockCount,
            shortLineRatio: blockCount > 0 ? Double(shortCount) / Double(blockCount) : 0,
            repeatedLineRatio: blockCount > 0 ? Double(repeatedCount) / Double(blockCount) : 0,
            largestBlockShare: characterCount > 0 ? Double(largest) / Double(characterCount) : 0,
            averageWordsPerBlock: blockCount > 0 ? Double(totalWords) / Double(blockCount) : 0)
    }
}

public enum ConfidenceScorer {
    /// Heuristic, content-free scoring. Tuned against real extraction
    /// fixtures rather than derived analytically — treat the thresholds as
    /// adjustable constants, not a formal model.
    public static func score(_ stats: CandidateStats) -> ExtractionConfidence {
        var score = 1.0
        var reasons: [String] = []

        if stats.characterCount < 200 {
            score -= 0.4
            reasons.append("very little text")
        }
        if stats.shortLineRatio > 0.5 {
            score -= 0.3
            reasons.append("high share of short lines")
        }
        if stats.repeatedLineRatio > 0.2 {
            score -= 0.2
            reasons.append("repeated lines")
        }
        if stats.averageWordsPerBlock < 5 {
            score -= 0.2
            reasons.append("low average words per block")
        }
        if stats.largestBlockShare > 0.4 {
            score += 0.15
            reasons.append("one dominant block of content")
        }
        if stats.blockCount == 0 {
            score = 0
            reasons = ["no content found"]
        }

        return ExtractionConfidence(score: score, reasons: reasons)
    }
}
