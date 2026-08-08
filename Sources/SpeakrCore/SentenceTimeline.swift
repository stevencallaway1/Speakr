import Foundation

/// Tracks per-sentence audio duration as it becomes known from synthesis, so
/// playback can seek by time (PRD §11.3's 15-second skip) with the same
/// granularity as pause/resume — sentence boundaries.
public struct SentenceTimeline: Equatable, Sendable {
    public private(set) var durations: [TimeInterval]

    public init(durations: [TimeInterval] = []) {
        self.durations = durations
    }

    public mutating func setDuration(_ duration: TimeInterval, at index: Int) {
        guard index >= 0 else { return }
        while durations.count <= index { durations.append(0) }
        durations[index] = duration
    }

    public var totalDuration: TimeInterval { durations.reduce(0, +) }

    /// Cumulative time at the start of `index`. Sentences without a known
    /// duration yet (0) simply don't add to the total.
    public func time(ofIndex index: Int) -> TimeInterval {
        guard index > 0, !durations.isEmpty else { return 0 }
        let upTo = min(index, durations.count)
        return durations[0..<upTo].reduce(0, +)
    }

    /// The sentence index whose span contains `time`.
    public func index(atTime time: TimeInterval) -> Int {
        guard !durations.isEmpty else { return 0 }
        var accumulated: TimeInterval = 0
        for (i, duration) in durations.enumerated() {
            accumulated += duration
            if time < accumulated { return i }
        }
        return durations.count - 1
    }

    /// The sentence index to land on after moving `delta` seconds (positive
    /// or negative) from `index`, clamped to the known range.
    public func seek(from index: Int, by delta: TimeInterval) -> Int {
        guard !durations.isEmpty else { return max(index, 0) }
        let currentTime = time(ofIndex: index)
        let target = max(0, currentTime + delta)
        let landed = self.index(atTime: target)
        return min(max(landed, 0), durations.count - 1)
    }
}
