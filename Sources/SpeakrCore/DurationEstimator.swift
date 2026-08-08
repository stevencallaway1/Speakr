import Foundation

/// Estimates spoken duration from normalized text length and refines the
/// estimate once real audio duration becomes available (PRD §10.2).
public enum DurationEstimator {
    /// Measured words-per-minute at 1.0x speed, by engine name.
    public static let wordsPerMinute: [String: Double] = [
        "Kokoro": 165,
        "Apple": 175,
        "Chatterbox": 150,
    ]
    public static let defaultWordsPerMinute: Double = 165

    /// A rough, pre-synthesis estimate from normalized text.
    public static func estimate(text: String, engine: String? = nil, speed: Double = 1.0) -> TimeInterval {
        let wordCount = max(text.split { $0.isWhitespace || $0.isNewline }.count, 1)
        let wpm = engine.flatMap { wordsPerMinute[$0] } ?? defaultWordsPerMinute
        let effectiveSpeed = max(speed, 0.01)
        return TimeInterval(wordCount) / (wpm * effectiveSpeed) * 60
    }

    /// Refine an initial estimate using how long actual playback has taken so
    /// far versus how much of the item has played. `fractionPlayed` is in
    /// (0, 1]; returns the original estimate when no data is available yet.
    public static func refine(estimate: TimeInterval, actualSoFar: TimeInterval,
                              fractionPlayed: Double) -> TimeInterval {
        guard fractionPlayed > 0, actualSoFar > 0 else { return estimate }
        let clamped = min(max(fractionPlayed, 0.01), 1)
        return actualSoFar / clamped
    }
}
