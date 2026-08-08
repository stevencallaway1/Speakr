import Foundation
import NaturalLanguage

public struct Sentence: Equatable, Sendable {
    public let index: Int
    public let text: String
    /// True for the last sentence of a paragraph — used to give paragraph
    /// boundaries a longer pause than ordinary inter-sentence silence.
    public let endsParagraph: Bool
    public init(index: Int, text: String, endsParagraph: Bool = false) {
        self.index = index
        self.text = text
        self.endsParagraph = endsParagraph
    }
}

/// Splits cleaned text into speakable sentences using NLTokenizer, then
/// re-splits sentences that are too long for comfortable TTS latency.
/// Paragraph breaks ("\n\n") are tracked so playback can pause longer there.
public enum SentenceSplitter {
    public static let maxSentenceLength = 400
    static let softWrapLength = 300

    public static func split(_ text: String) -> [Sentence] {
        var result: [String] = []
        var paragraphEndIndices: Set<Int> = []

        for paragraph in text.components(separatedBy: "\n\n") {
            let trimmedParagraph = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedParagraph.isEmpty else { continue }

            var pieces: [String] = []
            let tokenizer = NLTokenizer(unit: .sentence)
            tokenizer.string = trimmedParagraph
            tokenizer.enumerateTokens(in: trimmedParagraph.startIndex..<trimmedParagraph.endIndex) { range, _ in
                let raw = String(trimmedParagraph[range])
                // NLTokenizer treats newlines inside a token loosely; split on
                // line breaks it may have swallowed.
                for part in raw.components(separatedBy: "\n") {
                    let t = part.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { pieces.append(t) }
                }
                return true
            }
            if pieces.isEmpty {
                pieces = [trimmedParagraph]
            }

            var expanded: [String] = []
            for piece in pieces {
                if piece.count <= maxSentenceLength {
                    expanded.append(piece)
                } else {
                    expanded.append(contentsOf: splitLong(piece))
                }
            }
            guard !expanded.isEmpty else { continue }
            result.append(contentsOf: expanded)
            paragraphEndIndices.insert(result.count - 1)
        }

        return result.enumerated().map {
            Sentence(index: $0.offset, text: $0.element, endsParagraph: paragraphEndIndices.contains($0.offset))
        }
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
