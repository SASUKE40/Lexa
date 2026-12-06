import Foundation

nonisolated enum StreamEvent: Equatable, Sendable {
    case delta(String)
    /// Full text so far; replaces anything accumulated.
    case snapshot(String)
    case final(String)
    case error(String)
    case done
    case ignore
}

/// One parsed stream line: the text event and any token usage in the same JSON object.
nonisolated struct ParsedLine: Sendable {
    var event: StreamEvent
    var usage: TokenUsage?

    static let ignore = ParsedLine(event: .ignore)
}

nonisolated enum JSONLine {
    static func object(_ text: some StringProtocol) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
    }

    /// Extracts a human-readable error from common API error shapes.
    static func errorMessage(_ data: Data) -> String? {
        let json = try? JSONSerialization.jsonObject(with: data)
        let object = (json as? [String: Any]) ?? (json as? [[String: Any]])?.first
        return object.flatMap(errorMessage)
    }

    static func errorMessage(_ object: [String: Any]) -> String? {
        if let error = object["error"] as? [String: Any] {
            return (error["message"] as? String) ?? (error["code"] as? String) ?? "Unknown error."
        }
        if let error = object["error"] as? String { return error }
        if let detail = object["detail"] as? String { return detail }
        return nil
    }

    /// A finite, non-negative number from a JSON number or numeric string (not a Boolean).
    static func nonNegativeDouble(_ value: Any?) -> Double? {
        if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            let value = number.doubleValue
            return value.isFinite && value >= 0 ? value : nil
        }
        if let string = value as? String, let value = Double(string.trimmingCharacters(in: .whitespaces)),
           value.isFinite, value >= 0 {
            return value
        }
        return nil
    }
}

/// OpenAI-compatible `/chat/completions` server-sent events.
nonisolated enum OpenAIStreamParser {
    static func parse(line: String) -> StreamEvent { parseLine(line).event }

    /// Parses the JSON of a line one time for both the text and the usage.
    static func parseLine(_ line: String) -> ParsedLine {
        let line = line.trimmingCharacters(in: .whitespaces)
        guard line.hasPrefix("data:") else { return .ignore }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" { return ParsedLine(event: .done) }
        guard let object = JSONLine.object(payload) else { return .ignore }
        let usage = UsageParser.parse(object)
        if let message = JSONLine.errorMessage(object) { return ParsedLine(event: .error(message), usage: usage) }
        return ParsedLine(event: content(object, delta: true), usage: usage)
    }

    /// A non-streaming JSON response body.
    static func parse(body: Data) -> StreamEvent {
        guard let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else {
            return .error("The server sent a result that Lexa cannot read.")
        }
        if let message = JSONLine.errorMessage(object) { return .error(message) }
        return content(object, delta: false)
    }

    static func parseUsage(line: String) -> TokenUsage? { parseLine(line).usage }

    static func parseUsage(body: Data) -> TokenUsage? {
        guard let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else { return nil }
        return UsageParser.parse(object)
    }

    private static func content(_ object: [String: Any], delta: Bool) -> StreamEvent {
        guard let choice = (object["choices"] as? [[String: Any]])?.first else { return .ignore }
        if let delta = choice["delta"] as? [String: Any], let text = delta["content"] as? String {
            return text.isEmpty ? .ignore : .delta(text)
        }
        if let message = choice["message"] as? [String: Any], let text = message["content"] as? String {
            return .final(text)
        }
        return .ignore
    }
}

/// `claude -p --output-format stream-json --include-partial-messages`.
nonisolated enum ClaudeStreamParser {
    static func parse(line: String) -> StreamEvent { parseLine(line).event }

    static func parseUsage(line: String) -> TokenUsage? { parseLine(line).usage }

    /// Parses the JSON of a line one time for both the text and the usage.
    static func parseLine(_ line: String) -> ParsedLine {
        guard let object = JSONLine.object(line), let type = object["type"] as? String else { return .ignore }
        return ParsedLine(event: event(object, type: type), usage: type == "result" ? UsageParser.parse(object) : nil)
    }

    /// True for the `result` line, after which the CLI sends nothing more that Lexa uses.
    static func isResult(line: String) -> Bool {
        line.contains(#""type":"result""#) && JSONLine.object(line)?["type"] as? String == "result"
    }

    private static func event(_ object: [String: Any], type: String) -> StreamEvent {
        switch type {
        case "stream_event":
            guard let event = object["event"] as? [String: Any],
                  event["type"] as? String == "content_block_delta",
                  let delta = event["delta"] as? [String: Any],
                  delta["type"] as? String == "text_delta",
                  let text = delta["text"] as? String
            else { return .ignore }
            return .delta(text)
        case "assistant":
            let blocks = (object["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
            let text = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
            return text.isEmpty ? .ignore : .snapshot(text)
        case "result":
            let result = object["result"] as? String ?? ""
            let subtype = object["subtype"] as? String ?? "success"
            if object["is_error"] as? Bool == true || subtype != "success" {
                return .error(result.isEmpty ? subtype : result)
            }
            return .final(result)
        default:
            return .ignore
        }
    }
}

/// `codex exec --json` JSONL events.
nonisolated enum CodexStreamParser {
    static func parse(line: String) -> StreamEvent { parseLine(line).event }

    static func parseUsage(line: String) -> TokenUsage? { parseLine(line).usage }

    /// Parses the JSON of a line one time for both the text and the usage.
    static func parseLine(_ line: String) -> ParsedLine {
        guard let object = JSONLine.object(line), let type = object["type"] as? String else { return .ignore }
        return ParsedLine(event: event(object, type: type), usage: type == "turn.completed" ? UsageParser.parse(object) : nil)
    }

    /// True for the `turn.completed` line, after which the CLI sends nothing more that Lexa uses.
    static func isTurnCompleted(line: String) -> Bool {
        line.contains(#""turn.completed""#) && JSONLine.object(line)?["type"] as? String == "turn.completed"
    }

    private static func event(_ object: [String: Any], type: String) -> StreamEvent {
        switch type {
        case "item.completed", "item.updated":
            guard let item = object["item"] as? [String: Any],
                  let itemType = item["type"] as? String,
                  itemType == "agent_message" || itemType == "assistant_message",
                  let text = item["text"] as? String
            else { return .ignore }
            return type == "item.completed" ? .final(text) : .snapshot(text)
        case "turn.failed":
            let message = (object["error"] as? [String: Any])?["message"] as? String
            return .error(message ?? "The Codex task stopped.")
        case "error":
            return .error(object["message"] as? String ?? "Codex sent an error.")
        case "turn.completed":
            return .done
        default:
            return .ignore
        }
    }
}

/// `gemini --output-format stream-json` JSONL events.
nonisolated enum GeminiStreamParser {
    static func parse(line: String) -> StreamEvent { parseLine(line).event }

    static func parseUsage(line: String) -> TokenUsage? { parseLine(line).usage }

    /// Parses the JSON of a line one time for both the text and the usage.
    static func parseLine(_ line: String) -> ParsedLine {
        guard let object = JSONLine.object(line), let type = object["type"] as? String else { return .ignore }
        return ParsedLine(event: event(object, type: type), usage: type == "result" ? usage(object) : nil)
    }

    /// True for the `result` line, which is the last line of a headless run.
    static func isResult(line: String) -> Bool {
        line.contains(#""result""#) && JSONLine.object(line)?["type"] as? String == "result"
    }

    private static func event(_ object: [String: Any], type: String) -> StreamEvent {
        switch type {
        case "message":
            guard object["role"] as? String == "assistant", let content = object["content"] as? String else { return .ignore }
            return object["delta"] as? Bool == true ? .delta(content) : .snapshot(content)
        case "error":
            guard object["severity"] as? String == "error" else { return .ignore }
            return .error(object["message"] as? String ?? "Gemini CLI sent an error.")
        case "result":
            if object["status"] as? String == "error" {
                let message = (object["error"] as? [String: Any])?["message"] as? String
                return .error(message ?? "The Gemini CLI task stopped.")
            }
            return .done
        default:
            return .ignore
        }
    }

    private static func usage(_ object: [String: Any]) -> TokenUsage? {
        guard let stats = object["stats"] as? [String: Any] else { return nil }
        func count(_ key: String) -> Int { Int(JSONLine.nonNegativeDouble(stats[key]) ?? 0) }
        let usage = TokenUsage(inputTokens: count("input_tokens"), outputTokens: count("output_tokens"),
                               cachedInputTokens: count("cached"))
        return usage.isEmpty ? nil : usage
    }
}
