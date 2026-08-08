import Foundation

/// Prepares extracted text for speech. Pure functions; unit-tested.
public enum TextCleaner {

    public struct Options: Sendable {
        /// Deduplicate short repeated lines (navigation labels) — used for
        /// whole-window extraction, not for explicit selections.
        public var dedupeRepeatedLines: Bool
        /// How bare URLs are spoken.
        public var urlHandling: SpokenTextPreferences.URLHandling
        public init(dedupeRepeatedLines: Bool = false,
                   urlHandling: SpokenTextPreferences.URLHandling = .domainOnly) {
            self.dedupeRepeatedLines = dedupeRepeatedLines
            self.urlHandling = urlHandling
        }
    }

    public static func clean(_ input: String, options: Options = Options()) -> String {
        var text = input.precomposedStringWithCanonicalMapping

        // Strip zero-width and control characters (keep \n and \t).
        text = String(text.unicodeScalars.filter { scalar in
            if scalar == "\n" || scalar == "\t" { return true }
            if scalar.properties.generalCategory == .control { return false }
            return !Self.zeroWidth.contains(scalar)
        })

        // Replace bare URLs per the user's preference.
        text = replaceURLs(in: text, handling: options.urlHandling)

        // Remove markdown/interface artifacts.
        text = text.replacingOccurrences(of: #"(?m)^\s{0,3}#{1,6}\s+"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?m)^\s*[>|]\s?"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"[*_]{2,}"#, with: "", options: .regularExpression)
        // Bullet markers at line starts become sentence-ish breaks.
        text = text.replacingOccurrences(of: #"(?m)^\s*[•◦▪‣·*-]\s+"#, with: "", options: .regularExpression)

        // Code fences: replace fenced block content.
        text = text.replacingOccurrences(
            of: #"```[\s\S]*?```"#,
            with: " Code block skipped. ",
            options: .regularExpression)

        // Collapse emoji runs to a single emoji.
        text = collapseEmojiRuns(in: text)

        // Protect a few abbreviations that break sentence splitting.
        for (abbr, spoken) in Self.abbreviations {
            text = text.replacingOccurrences(of: abbr, with: spoken)
        }

        if options.dedupeRepeatedLines {
            text = dedupeShortRepeatedLines(in: text)
        }

        // Join hard-wrapped lines: line ends without terminal punctuation and
        // next line starts lowercase -> merge. Blank lines preserved as breaks.
        text = joinHardWraps(in: text)

        // Whitespace normalization: collapse runs; keep paragraph breaks.
        text = text.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text
    }

    // MARK: - Pieces

    static let zeroWidth: Set<Unicode.Scalar> = ["\u{200B}", "\u{200C}", "\u{200D}", "\u{FEFF}", "\u{00AD}", "\u{2060}"]

    static let abbreviations: [(String, String)] = [
        ("e.g.", "for example"),
        ("i.e.", "that is"),
        ("vs.", "versus"),
        ("etc.", "et cetera"),
    ]

    static func replaceURLs(in text: String,
                            handling: SpokenTextPreferences.URLHandling = .domainOnly) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: #"(https?://|www\.)[^\s<>"']+"#, options: [.caseInsensitive]) else { return text }
        let ns = text as NSString
        var result = ""
        var last = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            result += ns.substring(with: NSRange(location: last, length: match.range.location - last))
            let urlString = ns.substring(with: match.range)
            switch handling {
            case .full:
                result += urlString
            case .skip:
                break // omit entirely
            case .domainOnly:
                let normalized = urlString.hasPrefix("www.") ? "https://" + urlString : urlString
                if let host = URL(string: normalized)?.host {
                    let cleaned = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
                    result += "\(cleaned) link"
                }
            }
            last = match.range.location + match.range.length
        }
        result += ns.substring(from: last)
        return result
    }

    static func collapseEmojiRuns(in text: String) -> String {
        var result = ""
        var lastWasEmoji = false
        for ch in text {
            let isEmoji = ch.unicodeScalars.contains { $0.properties.isEmojiPresentation }
            if isEmoji && lastWasEmoji { continue }
            result.append(ch)
            lastWasEmoji = isEmoji
        }
        return result
    }

    /// Drop lines of <= 4 words whose exact text appears >= 3 times
    /// (navigation labels, "Reply", channel names…). Keeps first occurrence.
    static func dedupeShortRepeatedLines(in text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        var counts: [String: Int] = [:]
        for line in lines {
            let t = line.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty && t.split(separator: " ").count <= 4 {
                counts[t, default: 0] += 1
            }
        }
        var seen: Set<String> = []
        var out: [String] = []
        for line in lines {
            let t = line.trimmingCharacters(in: .whitespaces)
            if let c = counts[t], c >= 3 {
                if seen.contains(t) { continue }
                seen.insert(t)
            }
            out.append(line)
        }
        return out.joined(separator: "\n")
    }

    static func joinHardWraps(in text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        var out = ""
        for (i, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            out += trimmed
            guard i < lines.count - 1 else { break }
            let next = lines[i + 1].trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || next.isEmpty {
                out += "\n"
            } else if let lastChar = trimmed.last, !".!?:;\u{201D}\")".contains(lastChar),
                      let first = next.first, first.isLowercase {
                out += " "   // hard wrap inside a sentence
            } else {
                out += "\n"
            }
        }
        return out
    }
}
