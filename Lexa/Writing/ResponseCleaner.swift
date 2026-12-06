import Foundation

/// Normalizes raw model output into just the revised text.
nonisolated enum ResponseCleaner {
    /// Removes reasoning blocks. An unterminated block (still streaming) hides everything after it.
    /// The popup calls this for each streamed update, so it is a linear UTF-8 scan instead of a regex.
    /// It gives the same result as removing `(?s)<(think|thinking|reasoning)>.*?</\1>`, then everything
    /// from the first remaining opening tag.
    static func stripThinking(_ text: String) -> String {
        guard text.utf8.contains(UInt8(ascii: "<")) else { return text }

        // Pass 1: remove complete blocks. An opening tag without its closing tag stays for now.
        var out = ""
        var copyFrom = text.startIndex
        var index = text.startIndex
        while let open = text.utf8[index...].firstIndex(of: UInt8(ascii: "<")) {
            guard let tag = thinkingTag(in: text, at: open) else {
                index = text.utf8.index(after: open)
                continue
            }
            let bodyStart = text.utf8.index(open, offsetBy: tag.utf8.count + 2)
            if let close = closingTag(tag, in: text, from: bodyStart) {
                out += text[copyFrom..<open]
                copyFrom = close.upperBound
                index = close.upperBound
            } else {
                index = bodyStart
            }
        }
        out = copyFrom == text.startIndex ? text : out + text[copyFrom...]

        // Pass 2: an unterminated block (still streaming) hides everything after it.
        index = out.startIndex
        while let open = out.utf8[index...].firstIndex(of: UInt8(ascii: "<")) {
            if thinkingTag(in: out, at: open) != nil {
                out.removeSubrange(open...)
                break
            }
            index = out.utf8.index(after: open)
        }
        return out
    }

    /// The range of `</tag>` at or after `start`.
    private static func closingTag(_ tag: String, in text: String, from start: String.Index) -> Range<String.Index>? {
        let utf8 = text.utf8
        let close = "</\(tag)>".utf8
        var index = start
        while let open = utf8[index...].firstIndex(of: UInt8(ascii: "<")) {
            if utf8[open...].starts(with: close) { return open..<utf8.index(open, offsetBy: close.count) }
            index = utf8.index(after: open)
        }
        return nil
    }

    private static let thinkingTags = ["think", "thinking", "reasoning"]

    /// The tag name if `text` has `<think>`, `<thinking>` or `<reasoning>` at `index`.
    private static func thinkingTag(in text: String, at index: String.Index) -> String? {
        let rest = text.utf8[text.utf8.index(after: index)...]
        for tag in thinkingTags where rest.starts(with: tag.utf8) {
            let afterName = rest.index(rest.startIndex, offsetBy: tag.utf8.count)
            if afterName < rest.endIndex, rest[afterName] == UInt8(ascii: ">") { return tag }
        }
        return nil
    }

    /// The same result as `trimmingCharacters(in: .whitespacesAndNewlines)`, but it only looks at the ends.
    /// Foundation copies the full string, and the popup trims each streamed update.
    static func trimmed(_ text: String) -> String {
        let scalars = text.unicodeScalars
        let set = CharacterSet.whitespacesAndNewlines
        guard let first = scalars.firstIndex(where: { !set.contains($0) }) else { return "" }
        let last = scalars.lastIndex(where: { !set.contains($0) })!
        if first == scalars.startIndex, scalars.index(after: last) == scalars.endIndex { return text }
        return String(scalars[first...last])
    }

    /// Removes only the closed reasoning blocks at the start of the text (after whitespace).
    static func stripLeadingThinking(_ text: String) -> String {
        var start = text.startIndex
        while true {
            let open = text.unicodeScalars[start...].firstIndex { !CharacterSet.whitespacesAndNewlines.contains($0) } ?? text.endIndex
            guard open < text.endIndex, text.utf8[open] == UInt8(ascii: "<"),
                  let tag = thinkingTag(in: text, at: open),
                  let close = closingTag(tag, in: text, from: text.utf8.index(open, offsetBy: tag.utf8.count + 2))
            else { return String(text[start...]) }
            start = close.upperBound
        }
    }

    /// The index of the first `<think>`, `<thinking>` or `<reasoning>` in `text`.
    private static func firstThinkingTag(in text: String) -> String.Index? {
        var index = text.startIndex
        while let open = text.utf8[index...].firstIndex(of: UInt8(ascii: "<")) {
            if thinkingTag(in: text, at: open) != nil { return open }
            index = text.utf8.index(after: open)
        }
        return nil
    }

    /// Invariant: `clean(original, original) == original`, so an answer that changes nothing shows
    /// as "no changes" and Replace does not change the text of the user. Each step is skipped when
    /// the original itself has the pattern that the step removes.
    static func clean(_ output: String, original: String) -> String {
        let trimmedOriginal = trim(original)
        // Text about LLMs can contain "<think>" itself. Then remove only the leading reasoning
        // blocks, which reasoning models put before the answer, and keep the tags of the user.
        // If the original starts with such a tag, remove nothing.
        let thinking: String
        switch firstThinkingTag(in: trimmedOriginal) {
        case nil: thinking = stripThinking(output)
        case trimmedOriginal.startIndex: thinking = output
        default: thinking = stripLeadingThinking(output)
        }
        var text = trim(thinking)

        if !trimmedOriginal.hasPrefix("```"),
           let match = text.wholeMatch(of: #/(?s)```[\w+-]*[ \t]*\n(.*?)\n?```/#) {
            text = trim(String(match.1))
        }

        if text.hasPrefix("<text>"), text.hasSuffix("</text>"), !trimmedOriginal.hasPrefix("<text>") {
            text = trim(String(text.dropFirst(6).dropLast(7)))
        }

        let lines = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        if lines.count == 2, isPreamble(lines[0]), !isPreamble(trimmedOriginal.split(separator: "\n").first ?? "") {
            text = trim(String(lines[1]))
        }

        for (open, close) in [("\"", "\""), ("\u{201C}", "\u{201D}")] where text.count >= 2 {
            if text.hasPrefix(open), text.hasSuffix(close), !trimmedOriginal.hasPrefix(open),
               !text.dropFirst().dropLast().contains(open), !text.dropFirst().dropLast().contains(close) {
                text = String(text.dropFirst().dropLast())
            }
        }

        let leading = original.prefix { $0.isWhitespace }
        let trailing = trimmedOriginal.isEmpty ? "" : String(original.reversed().prefix { $0.isWhitespace }.reversed())
        return leading + text + trailing
    }

    private static func isPreamble(_ line: Substring) -> Bool {
        line.wholeMatch(of: #/(?i)\s*(sure|certainly|of course|okay|ok|here(['’]s| is| are)|corrected|revised|improved|rewritten|translated|translation|fixed|edited|updated)\b.{0,80}:\s*/#) != nil
    }

    private static func trim(_ text: String) -> String { trimmed(text) }
}
