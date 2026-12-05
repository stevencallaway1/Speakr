import Foundation

/// Decides when to tell the browser companion that a sentence started, so
/// the page can move its highlight and pace word highlighting by the
/// sentence's audio length.
///
/// A sentence is announced once when it starts. If it started before its
/// audio length was known (synthesis fell behind playback), it is announced
/// again when the length arrives — at that point its audio is only now
/// starting, so the page restarts its word timing in step.
public struct SentenceAnnouncer: Equatable, Sendable {
    private var lastIndex: Int?
    private var lastHadDuration = false

    public init() {}

    /// Forget what was announced (a new session, or a seek).
    public mutating func reset() {
        lastIndex = nil
        lastHadDuration = false
    }

    /// Returns the duration in milliseconds to announce for `index` (nil
    /// meaning "unknown"), or `.none` when nothing should be sent.
    public mutating func announce(index: Int, duration: TimeInterval?) -> Announcement? {
        let known = duration.map { $0 > 0 } ?? false
        if lastIndex == index && (lastHadDuration || !known) { return nil }
        lastIndex = index
        lastHadDuration = known
        return Announcement(index: index, durationMs: known ? Int((duration! * 1000).rounded()) : nil)
    }

    public struct Announcement: Equatable, Sendable {
        public let index: Int
        public let durationMs: Int?
    }
}
