import Foundation
import CryptoKit

/// Persists reading positions for long texts so a re-read can offer to resume.
/// Stores only a SHA-256 of the cleaned text — never content. LRU-capped.
public final class ResumeStore {
    public struct Entry: Codable, Equatable {
        public let textHash: String
        public var sentenceIndex: Int
        public var sentenceCount: Int
        public var updatedAt: Date
    }

    public static let maxEntries = 50
    /// Positions are only worth saving for texts at least this long.
    public static let minSentenceCount = 25

    private let fileURL: URL
    private var entries: [Entry]
    private let queue = DispatchQueue(label: "speakr.resume-store")

    public init(fileURL: URL) {
        self.fileURL = fileURL
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = decoded
        } else {
            entries = []
        }
    }

    public static func hash(of text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    public func savePosition(textHash: String, sentenceIndex: Int, sentenceCount: Int) {
        queue.sync {
            guard sentenceCount >= Self.minSentenceCount,
                  sentenceIndex > 0, sentenceIndex < sentenceCount - 1 else {
                entries.removeAll { $0.textHash == textHash }
                persist()
                return
            }
            entries.removeAll { $0.textHash == textHash }
            entries.append(Entry(textHash: textHash, sentenceIndex: sentenceIndex,
                                 sentenceCount: sentenceCount, updatedAt: Date()))
            if entries.count > Self.maxEntries {
                entries.sort { $0.updatedAt < $1.updatedAt }
                entries.removeFirst(entries.count - Self.maxEntries)
            }
            persist()
        }
    }

    public func position(for textHash: String) -> Entry? {
        queue.sync { entries.first { $0.textHash == textHash } }
    }

    public func clear(textHash: String) {
        queue.sync {
            entries.removeAll { $0.textHash == textHash }
            persist()
        }
    }

    public func clearAll() {
        queue.sync {
            entries = []
            persist()
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
