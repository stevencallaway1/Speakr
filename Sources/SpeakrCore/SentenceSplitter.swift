import Foundation
import NaturalLanguage

public struct Sentence: Equatable, Sendable {
    public let index: Int
    public let text: String
    public init(index: Int, text: String) {
        self.index = index
        self.text = text
    }
}

/// Splits cleaned text into speakable sentences using NLTokenizer, then
/// re-splits sentences that are too long for comfortable TTS latency.
public enum SentenceSplitter {
    public static let maxSentenceLength = 400
    static let softWrapLength = 300

    public static func split(_ text: String) -> [Sentence] {
        var pieces: [String] = []
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let raw = String(text[range])
            // NLTokenizer treats newlines inside a token loosely; split on
            // paragraph breaks it may have swallowed.
            for part in raw.components(separatedBy: "\n") {
                let t = part.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { pieces.append(t) }
            }
            return true
        }
        if pieces.isEmpty {
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { pieces = [t] }
        }

        var result: [String] = []
        for piece in pieces {
            if piece.count <= maxSentenceLength {
                result.append(piece)
            } else {
                result.append(contentsOf: splitLong(piece))
            }
        }
        return result.enumerated().map { Sentence(index: $0.offset, text: $0.element) }
    }

    /// Split an overlong sentence at clause boundaries, else at word
    /// boundaries near `softWrapLength`.
    static func splitLong(_ sentence: String) -> [String] {
        var chunks: [String] = []
        var current = ""
        let clauseEnders: Set<Character> = [";", ":", "—", ","]
        for word in sentence.split(separator: " ", omittingEmptySubsequences: true) {
            if current.isEmpty {
                current = String(word)
            } else if current.count + word.count + 1 > softWrapLength {
                chunks.append(current)
                current = String(word)
            } else {
                current += " " + word
                if let last = word.last, clauseEnders.contains(last), current.count > softWrapLength / 2 {
                    chunks.append(current)
                    current = ""
                }
            }
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }
}
