import Foundation

/// Local-only, content-free product-health counters (PRD §20). Never stores
/// extracted text, URLs, file names, or window titles — only counts and
/// durations, keyed by extractor/source-type labels.
public struct PlaybackMetrics: Equatable, Sendable {
    public private(set) var timeToFirstAudioSamples: [TimeInterval] = []
    public private(set) var underrunCount: Int = 0
    public private(set) var neuralToAppleFallbackCount: Int = 0
    public private(set) var extractorSuccessCounts: [String: Int] = [:]
    public private(set) var extractorFailureCounts: [String: Int] = [:]
    /// Total "Read This" invocations, and how many of those began correct
    /// audio on the first try without a chooser — the PRD §20 headline
    /// metric ("successful first-attempt reads").
    public private(set) var readThisInvocationCount: Int = 0
    public private(set) var readThisFirstAttemptSuccessCount: Int = 0

    public init() {}

    public mutating func recordTimeToFirstAudio(_ seconds: TimeInterval) {
        timeToFirstAudioSamples.append(seconds)
    }

    public mutating func recordUnderrun() {
        underrunCount += 1
    }

    public mutating func recordFallbackToApple() {
        neuralToAppleFallbackCount += 1
    }

    public mutating func recordExtractorSuccess(_ label: String) {
        extractorSuccessCounts[label, default: 0] += 1
    }

    public mutating func recordExtractorFailure(_ label: String) {
        extractorFailureCounts[label, default: 0] += 1
    }

    public mutating func recordReadThisInvocation(succeededWithoutChooser: Bool) {
        readThisInvocationCount += 1
        if succeededWithoutChooser { readThisFirstAttemptSuccessCount += 1 }
    }

    public var medianTimeToFirstAudio: TimeInterval? {
        guard !timeToFirstAudioSamples.isEmpty else { return nil }
        let sorted = timeToFirstAudioSamples.sorted()
        let mid = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[mid - 1] + sorted[mid]) / 2
        }
        return sorted[mid]
    }

    /// Fraction of attempts for `label` that succeeded, or nil if there have
    /// been no attempts recorded yet.
    public func successRate(for label: String) -> Double? {
        let success = extractorSuccessCounts[label] ?? 0
        let failure = extractorFailureCounts[label] ?? 0
        let total = success + failure
        guard total > 0 else { return nil }
        return Double(success) / Double(total)
    }

    public var firstAttemptSuccessRate: Double? {
        guard readThisInvocationCount > 0 else { return nil }
        return Double(readThisFirstAttemptSuccessCount) / Double(readThisInvocationCount)
    }
}
