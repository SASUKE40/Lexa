import CoreGraphics
import Foundation
import Testing
@testable import Lexa

// Property tests for bugs that Lexa fixed in the past.
// Each suite names the fix: a commit, or the example test that first pinned the bug.
// The example tests stay. These tests examine the same rule on many random inputs.
// The suites are nonisolated so that their loops do not hold the main actor
// (time-bound tests such as CLIRunnerTests must be able to resume while these run).

// MARK: - Shared generators

private nonisolated enum Words {
    /// Plain words: no quotes, backticks, angle brackets, or colons, and no preamble keywords
    /// ("Sure", "Here", "Corrected", ...), so ResponseCleaner must keep them as they are.
    static let plain = [
        "the", "cat", "sat", "on", "mat", "Lexa", "draft", "it's", "résumé", "naïve",
        "日本語", "我爱你", "👋", "🇺🇸", "e\u{301}", "42", "3.5", "-", "(note)", "a/b", "#tag", "50%",
    ]

    static func sentence(_ gen: inout Gen, limit: Int = 12) -> String {
        let count = gen.int(1...max(1, min(gen.size, limit)))
        return gen.array(count: count) { $0.pick(plain) }.joined(separator: " ")
    }

    /// One or more lines of plain words.
    static func lines(_ gen: inout Gen) -> String {
        let count = gen.int(1...3)
        return gen.array(count: count) { sentence(&$0) }.joined(separator: gen.pick(["\n", "\n\n"]))
    }

    static func whitespace(_ gen: inout Gen) -> String {
        gen.string([" ", "\t", "\n"], limit: 4)
    }
}

private nonisolated func json(_ object: Any) -> String {
    String(decoding: try! JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed]), as: UTF8.self)
}

/// Any text, with the difficult cases: quotes, backslashes, control characters, and emoji.
private nonisolated func anyText(_ gen: inout Gen) -> String {
    gen.string(["a", "Z", " ", "\"", "\\", "/", "\n", "\t", "é", "日", "👋", "{", "}", ":", ",", "[DONE]", "\u{0}"], limit: 20)
}

// MARK: - ResponseCleaner (first commit 1d23231: keepsLegitimateFirstLineWithColon,
// stripsWrappingQuotesOnlyWhenAdded, keepsFencesWhenOriginalHadThem, preservesSurroundingWhitespaceOfOriginal,
// hidesUnterminatedThinkingWhileStreaming)

nonisolated struct ResponseCleanerProperties {
    /// Text that has the shapes that the cleaner removes from model output: wrapping quotes,
    /// code fences, and a first line that ends with a colon.
    private static func trickyOriginal(_ gen: inout Gen) -> String {
        let body = Words.lines(&gen)
        let core: String
        switch gen.int(0...6) {
        case 0: core = "\"" + body + "\""
        case 1: core = "\u{201C}" + body + "\u{201D}"
        case 2: core = "```" + gen.pick(["", "swift", "text"]) + "\n" + body + "\n```"
        case 3:
            let first = gen.pick(["Here is the plan:", "Updated:", "Sure, here are the notes:", "Translation: ", "Fixed: two bugs", "Agenda:"])
            core = first + "\n" + body
        case 4: core = "\"Hi,\" she said. " + body
        case 5: core = ""
        default: core = body
        }
        return Words.whitespace(&gen) + core + Words.whitespace(&gen)
    }

    /// When the model sends the original text back with no change, the user must get exactly that text.
    /// The earlier bugs removed quotes, fences, "Label:" first lines, or whitespace that the user wrote.
    @Test func modelEchoOfTheOriginalComesBackUnchanged() {
        forAll(Self.trickyOriginal) { original in
            ResponseCleaner.clean(original, original: original) == original
        }
    }

    /// Wrappers that the model adds (thinking block, code fence, <text> tags, a preamble line, quotes)
    /// go away in any combination. The whitespace around the original stays.
    @Test func addedWrappersAreRemovedInAnyCombination() {
        forAll({ gen -> (output: String, original: String, body: String) in
            let body = Words.lines(&gen)
            var output = body
            if gen.bool() { output = gen.pick(["\"", "\u{201C}"]) == "\"" ? "\"" + output + "\"" : "\u{201C}" + output + "\u{201D}" }
            if gen.bool() {
                let preamble = gen.pick(["Here is the corrected text:", "Sure! Here's the revised version:", "Corrected:", "Of course. Here is the translation:"])
                output = preamble + gen.pick(["\n", "\n\n"]) + output
            }
            if gen.bool() { output = "<text>\n" + output + "\n</text>" }
            if gen.bool() { output = "```" + gen.pick(["", "text", "markdown", "c++", "objective-c"]) + gen.pick(["", " "]) + "\n" + output + "\n```" }
            if gen.bool() {
                let tag = gen.pick(["think", "thinking", "reasoning"])
                output = "<\(tag)>" + Words.lines(&gen) + "</\(tag)>\n" + output
            }
            let original = Words.whitespace(&gen) + Words.sentence(&gen) + Words.whitespace(&gen)
            return (output, original, body)
        }) { input in
            let leading = String(input.original.prefix { $0.isWhitespace })
            let trailing = String(input.original.reversed().prefix { $0.isWhitespace }.reversed())
            return ResponseCleaner.clean(input.output, original: input.original) == leading + input.body + trailing
        }
    }

    /// While a reply streams, the popup must never show reasoning text. After the full opening tag,
    /// each partial stream shows only a prefix of the answer.
    @Test func partialThinkingBlocksNeverShowReasoning() {
        forAll({ gen -> (stream: String, answer: String, cut: Int) in
            let tag = gen.pick(["think", "thinking", "reasoning"])
            let answer = Words.lines(&gen)
            let stream = "<\(tag)>" + Words.lines(&gen) + "</\(tag)>" + answer
            let cut = gen.int(("<\(tag)>").count...stream.count)
            return (stream, answer, cut)
        }) { input in
            let partial = String(input.stream.prefix(input.cut))
            return input.answer.hasPrefix(ResponseCleaner.stripThinking(partial))
        }
    }
}

// MARK: - TextDiff (first commit 1d23231: renderedNewTextMatchesResult, adjacentReplacementsAreGrouped)

nonisolated struct TextDiffProperties {
    private static let tokens = [
        "word", "teh", "the", "cat", "dog", "don't", " ", "  ", "\n", "\t", ",", ".", "!", "?",
        "我", "爱", "你", "の", "👋", "👨‍👩‍👧", "e\u{301}", "naïve", "_x_",
    ]

    private static func textPair(_ gen: inout Gen) -> (old: String, new: String) {
        let old = gen.array { $0.pick(tokens) }
        var new = old
        if gen.bool(0.2) {
            new = gen.array { $0.pick(tokens) }
        } else {
            for _ in 0..<gen.int(0...4) {
                let index = gen.int(0...new.count)
                switch gen.int(0...2) {
                case 0: new.insert(gen.pick(tokens), at: index)
                case 1 where index < new.count: new.remove(at: index)
                case 2 where index < new.count: new[index] = gen.pick(tokens)
                default: break
                }
            }
        }
        return (old.joined(), new.joined())
    }

    /// The diff must render exactly the text that Lexa pastes.
    @Test func renderedTextIsAlwaysTheNewText() {
        forAll(Self.textPair) { pair in
            TextDiff.newText(TextDiff.diff(pair.old, pair.new)) == pair.new
        }
    }

    /// Segments are grouped: no empty segment, no two segments of the same kind side by side,
    /// and a removal always comes before its addition.
    @Test func segmentsAreGroupedAsRemovedThenAdded() {
        forAll(Self.textPair) { pair in
            let segments = TextDiff.diff(pair.old, pair.new)
            let adjacent = zip(segments, segments.dropFirst())
            return segments.allSatisfy { !$0.text.isEmpty }
                && adjacent.allSatisfy { $0.kind != $1.kind }
                && !adjacent.contains { $0.kind == .added && $1.kind == .removed }
        }
    }

    @Test func identicalTextHasNoChanges() {
        forAll({ gen in gen.string(Self.tokens) }) { text in
            let segments = TextDiff.diff(text, text)
            return TextDiff.isUnchanged(segments) && segments == (text.isEmpty ? [] : [DiffSegment(.same, text)])
        }
    }
}

// MARK: - Stream parsers

nonisolated struct StreamParserProperties {
    /// First commit 1d23231 (ignoresRoleOnlyAndReasoningDeltas): any content survives the SSE
    /// round trip, and an empty delta is ignored, not shown as text.
    @Test func openAIDeltaContentRoundTrips() {
        forAll({ gen -> (line: String, text: String) in
            let text = anyText(&gen)
            let payload = json(["id": "x", "choices": [["index": 0, "delta": ["content": text]]]])
            return (gen.pick(["data:", "data: ", "  data:  "]) + payload + Words.whitespace(&gen).replacingOccurrences(of: "\n", with: " "), text)
        }) { input in
            OpenAIStreamParser.parse(line: input.line) == (input.text.isEmpty ? .ignore : .delta(input.text))
        }
    }

    @Test func reasoningAndRoleOnlyDeltasAreIgnored() {
        forAll({ gen -> String in
            let delta: [String: Any] = gen.bool()
                ? [gen.pick(["reasoning", "reasoning_content", "thinking"]): anyText(&gen)]
                : ["role": "assistant", "content": ""]
            return "data: " + json(["choices": [["delta": delta]]])
        }) { line in
            OpenAIStreamParser.parse(line: line) == .ignore
        }
    }

    /// RealCLIOutputTests.claudeExpiredLoginIsAnErrorEvenWithSuccessSubtype: Claude Code can send
    /// `"subtype":"success"` with `"is_error":true` for an expired login. That must never show as a result.
    @Test func claudeResultWithIsErrorIsNeverAFinalResult() {
        forAll({ gen -> (line: String, isError: Bool, subtype: String, result: String) in
            let isError = gen.bool()
            let subtype = gen.pick(["success", "success", "error_max_turns", "error_during_execution"])
            let result = anyText(&gen)
            let line = json(["type": "result", "subtype": subtype, "is_error": isError, "result": result, "terminal_reason": "api_error"])
            return (line, isError, subtype, result)
        }) { input in
            let event = ClaudeStreamParser.parse(line: input.line)
            if input.isError || input.subtype != "success" {
                if case .error = event { return true }
                return false
            }
            return event == .final(input.result)
        }
    }

    /// The login errors of the Claude Code CLI (in any letter case, inside any text) point to sign-in.
    @Test func claudeLoginErrorsPointToSignIn() {
        forAll({ gen -> String in
            let phrase = gen.pick([
                "Not logged in", "Invalid API key · Please run /login", "OAuth token has expired",
                "Anthropic profile login expired", "authentication_error", "401 Unauthorized",
            ])
            let cased = String(phrase.map { gen.bool() ? Character($0.uppercased()) : Character($0.lowercased()) })
            return anyText(&gen) + cased + anyText(&gen)
        }) { message in
            ClaudeCodeBackend.friendly(message) == ClaudeCodeBackend.signInMessage
        }
    }

    /// First commit 1d23231 (extractsErrorsFromCommonShapes): Gemini sends its error in an array.
    /// All the common error shapes give the server message.
    @Test func errorMessageIsFoundInAllCommonShapes() {
        forAll({ gen -> (body: Data, message: String) in
            let message = "E" + anyText(&gen)
            let shapes: [Any] = [
                ["error": ["message": message, "code": 400]],
                [["error": ["code": 400, "message": message, "status": "INVALID_ARGUMENT"]]],
                ["error": message],
                ["detail": message],
            ]
            return (try! JSONSerialization.data(withJSONObject: gen.pick(shapes)), message)
        }) { input in
            JSONLine.errorMessage(input.body) == input.message
        }
    }
}

// MARK: - Token usage (96a57fb)

nonisolated struct UsageProperties {
    /// Anthropic reports uncached `input_tokens` apart from the cache read and cache creation tokens.
    /// The total input must include all three, and only cache reads count as cached.
    @Test func claudeInputIncludesCacheReadAndCreation() {
        forAll({ gen -> (line: String, input: Int, read: Int, creation: Int, output: Int) in
            let input = gen.int(0...2_000_000), read = gen.int(0...2_000_000)
            let creation = gen.int(0...2_000_000), output = gen.int(0...200_000)
            let line = json([
                "type": "result", "subtype": "success", "is_error": false, "result": "x",
                "total_cost_usd": gen.double(0..<5),
                "usage": ["input_tokens": input, "cache_read_input_tokens": read, "cache_creation_input_tokens": creation, "output_tokens": output],
            ])
            return (line, input, read, creation, output)
        }) { sample in
            guard let usage = ClaudeStreamParser.parseUsage(line: sample.line) else { return false }
            return usage.inputTokens == sample.input + sample.read + sample.creation
                && usage.cachedInputTokens == sample.read
                && usage.outputTokens == sample.output
        }
    }

    /// OpenAI-style usage already includes cached tokens in `prompt_tokens`, so they are not added again.
    @Test func openAICachedTokensAreNotCountedTwice() {
        forAll({ gen -> (line: String, prompt: Int, cached: Int, completion: Int) in
            let prompt = gen.int(0...2_000_000), completion = gen.int(1...200_000)
            let cached = gen.int(0...prompt)
            let line = "data: " + json(["choices": [], "usage": ["prompt_tokens": prompt, "completion_tokens": completion, "prompt_tokens_details": ["cached_tokens": cached]]])
            return (line, prompt, cached, completion)
        }) { sample in
            OpenAIStreamParser.parseUsage(line: sample.line)
                == TokenUsage(inputTokens: sample.prompt, outputTokens: sample.completion, cachedInputTokens: sample.cached)
        }
    }

    /// Servers send strange values: booleans, negative numbers, strings, NaN-like text.
    /// A parsed usage never has negative counts, more cached than total input, or a negative cost,
    /// and booleans never count as tokens.
    @Test func parsedUsageIsAlwaysConsistent() {
        let keys = ["prompt_tokens", "completion_tokens", "input_tokens", "output_tokens", "cache_read_input_tokens",
                    "cache_creation_input_tokens", "cached_input_tokens", "cost"]
        forAll({ gen -> [String: Any] in
            var usage: [String: Any] = [:]
            for key in gen.subset(keys) {
                usage[key] = gen.pick([
                    gen.int(-1_000...1_000_000) as Any, gen.double(-5..<5) as Any, true as Any, false as Any,
                    "12" as Any, "-3" as Any, "nan" as Any, "inf" as Any,
                ])
            }
            var object: [String: Any] = ["usage": usage]
            if gen.bool(0.3) { object["total_cost_usd"] = gen.pick([gen.double(-1..<1) as Any, true as Any, "0.5" as Any]) }
            return object
        }) { object in
            guard let usage = UsageParser.parse(object) else { return true }
            return usage.inputTokens >= 0 && usage.outputTokens >= 0
                && (0...usage.inputTokens).contains(usage.cachedInputTokens)
                && usage.costUSD.map { $0.isFinite && $0 >= 0 } ?? true
        }
    }

    @Test func booleanTokenCountsAreIgnored() {
        forAll({ gen -> [String: Any] in
            let keys = gen.subset(["prompt_tokens", "completion_tokens", "input_tokens", "output_tokens", "cached_input_tokens"])
            return ["usage": Dictionary(uniqueKeysWithValues: keys.map { ($0, gen.bool() as Any) })]
        }) { object in
            UsageParser.parse(object) == nil
        }
    }

    /// TokenUsage keeps its rules for any input, and an estimated cost is never negative.
    /// When cache reads cost less than input, more cached tokens never make a request cost more.
    @Test func tokenUsageAndEstimatedCostStayValid() {
        forAll({ gen -> (usage: TokenUsage, pricing: ModelPricing) in
            let cost = gen.pick([nil, -1, .nan, .infinity, gen.double(0..<3)] as [Double?])
            let usage = TokenUsage(inputTokens: gen.int(-1_000...1_000_000), outputTokens: gen.int(-1_000...1_000_000),
                                   cachedInputTokens: gen.int(-1_000...2_000_000), costUSD: cost)
            let prompt = gen.double(0..<0.00002)
            let pricing = ModelPricing(promptPerToken: prompt, completionPerToken: gen.double(0..<0.0001),
                                       cacheReadPerToken: gen.bool() ? prompt * gen.double(0..<1) : nil)
            return (usage, pricing)
        }) { input in
            let usage = input.usage
            let uncached = TokenUsage(inputTokens: usage.inputTokens, outputTokens: usage.outputTokens)
            let estimated = usage.withEstimatedCost(input.pricing).costUSD ?? 0
            return usage.inputTokens >= 0 && usage.outputTokens >= 0
                && (0...usage.inputTokens).contains(usage.cachedInputTokens)
                && usage.costUSD.map { $0.isFinite && $0 >= 0 } ?? true
                && estimated >= 0
                && input.pricing.cost(for: usage) <= input.pricing.cost(for: uncached) * (1 + 1e-9) + 1e-15
        }
    }
}

// MARK: - Model list order (96a57fb: "strict total ordering", parseModelsPlacesUndatedModelsLastInAlphabeticalOrder,
// parseModelsUndatedOrderingIsConsistentAndSkipsEmptyPrefix)

nonisolated struct ModelListProperties {
    private static let families = ["gemini", "gpt", "llama", "claude", "a", "qwen-max"]
    private static let versions = ["", "-1", "-2", "-2.0", "-3.2", "-3.10", "-1.5", "-1."]
    private static let suffixes = ["", "-flash", "-pro", "-001", "-preview-09-2025", "-2025-09-01", "-20241022", "-2025-09", "-latest"]

    private static func modelID(_ gen: inout Gen) -> String {
        gen.pick(["", "", "models/"]) + gen.pick(families) + gen.pick(versions) + gen.pick(suffixes)
    }

    /// A raw `/models` entry, with the different date shapes that servers send (and some bad ones).
    private static func entry(_ gen: inout Gen) -> [String: Any] {
        var entry: [String: Any] = [gen.bool(0.8) ? "id" : "name": gen.bool(0.03) ? "models/" : modelID(&gen)]
        switch gen.int(0...9) {
        case 0: entry["created"] = gen.pick([1_725_148_800, 1_756_684_800, 1_760_000_000])
        case 1: entry["created"] = gen.pick([1_756_684_800_000, 1_760_000_000_000])
        case 2: entry["created"] = gen.bool()
        case 3: entry["created"] = gen.pick([0, -5])
        case 4: entry["release_date"] = gen.pick(["2025-09-01", "2024-11-20"])
        case 5: entry["created_at"] = "2025-09-01T00:00:00.000Z"
        default: break
        }
        return entry
    }

    private static func payload(_ entries: [[String: Any]]) -> Data {
        try! JSONSerialization.data(withJSONObject: ["data": entries])
    }

    private static func entries(_ gen: inout Gen) -> [[String: Any]] {
        gen.array(limit: 25, entry)
    }

    /// The order must not depend on the order that the server sends. (A comparator that is not a strict
    /// weak order gives a different list for the same models.)
    @Test func orderDoesNotDependOnServerOrder() {
        forAll({ gen -> (entries: [[String: Any]], shuffled: [[String: Any]], provider: String) in
            let entries = Self.entries(&gen)
            return (entries, gen.shuffled(entries), gen.pick([Provider.gemini.id, Provider.groq.id, Provider.ollama.id]))
        }) { input in
            ModelList.parse(Self.payload(input.entries), providerID: input.provider)
                == ModelList.parse(Self.payload(input.shuffled), providerID: input.provider)
        }
    }

    /// No empty or "models/" IDs, no duplicates, dated models first (newest first), and booleans,
    /// zero, or negative values never become a release date.
    @Test func listIsCleanAndNewestFirst() {
        forAll(Self.entries) { entries in
            let models = ModelList.parse(Self.payload(entries), providerID: Provider.gemini.id)
            let dates = models.map(\.releaseDate)
            let firstUndated = dates.firstIndex { $0 == nil } ?? dates.count
            let dated = dates[..<firstUndated].compactMap { $0?.timestamp }
            return models.allSatisfy { !$0.id.isEmpty && !$0.id.hasPrefix("models/") }
                && Set(models.map(\.id)).count == models.count
                && dates[firstUndated...].allSatisfy { $0 == nil }
                && zip(dated, dated.dropFirst()).allSatisfy { $0 >= $1 }
                && models.allSatisfy { $0.releaseDate.map { $0.timestamp > 0 } ?? true }
        }
    }

    /// A boolean, zero, negative, or empty date field never makes a model dated.
    @Test func invalidDateFieldsGiveNoReleaseDate() {
        forAll({ gen -> [String: Any] in
            var entry: [String: Any] = ["id": gen.pick(Self.families) + gen.pick(Self.versions) + gen.pick(["", "-flash", "-001"])]
            let value: Any = gen.pick([true, false, 0, -5, -1_760_000_000, "", "  ", "soon"] as [Any])
            entry[gen.pick(["created", "release_date", "created_at", "released_at", "modified_at"])] = value
            return entry
        }) { entry in
            ModelList.parse(Self.payload([entry]), providerID: Provider.groq.id).first?.releaseDate == nil
        }
    }

    /// Undated models of one family come in numeric version order, newest first ("3.10" before "3.2",
    /// and "2" equal to "2.0").
    @Test func undatedVersionsSortNumerically() {
        forAll({ gen -> [String] in
            let family = gen.pick(["gemini", "llama", "a"])
            return gen.array(limit: 10) { gen in
                family + "-" + gen.array(count: gen.int(1...3)) { "\($0.int(0...12))" }.joined(separator: ".")
            }
        }) { ids in
            let models = ModelList.parse(Self.payload(ids.map { ["id": $0] }), providerID: Provider.groq.id)
            let versions = models.map { model -> [Int] in
                var parts = model.id.split(separator: "-").last!.split(separator: ".").map { Int($0)! }
                while parts.count > 1, parts.last == 0 { parts.removeLast() }
                return parts
            }
            return zip(versions, versions.dropFirst()).allSatisfy { !$0.lexicographicallyPrecedes($1) }
        }
    }

    /// OpenRouter keeps only free models, with `openrouter/free` first.
    @Test func openRouterKeepsOnlyFreeModels() {
        forAll({ gen in
            gen.array(limit: 20) { gen -> [String: Any] in
                ["id": gen.pick(["meta", "google", "qwen"]) + "/" + Self.modelID(&gen) + gen.pick(["", ":free", ":free", ":beta"]),
                 "created": gen.pick([1_700_000_000, 1_760_000_000])]
            }
        }) { entries in
            let ids = ModelList.parse(Self.payload(entries), providerID: Provider.openRouter.id).map(\.id)
            let free = Set(entries.compactMap { $0["id"] as? String }.filter { $0.hasSuffix(":free") })
            return ids.first == "openrouter/free" && Set(ids.dropFirst()) == free && ids.count == free.count + 1
        }
    }

    /// Revision-pinned IDs ("gemini-2.5-flash-001") get the date of their base model.
    @Test func revisionPinnedIDsGetTheBaseModelDate() {
        forAll({ gen -> (base: String, revision: String, timestamp: Int) in
            let base = gen.pick(["gemini", "gemma"]) + "-" + "\(gen.int(1...9)).\(gen.int(0...9))" + gen.pick(["-flash", "-pro", ""])
            return (base, String(format: "%03d", gen.int(1...999)), gen.int(1_600_000_000...1_800_000_000))
        }) { input in
            let known = [input.base.uppercased(): ModelReleaseDate(timestamp: TimeInterval(input.timestamp))]
            let models = ModelList.parse(Self.payload([["id": "models/\(input.base)-\(input.revision)"]]),
                                         providerID: Provider.gemini.id, knownDates: known)
            return models.first?.releaseDate?.timestamp == TimeInterval(input.timestamp)
        }
    }
}

// MARK: - Endpoint join (first commit 1d23231: endpointJoinsWithoutDoubleSlashes)

nonisolated struct EndpointProperties {
    @Test func endpointNeverHasDoubleSlashes() {
        forAll({ gen -> (base: String, canonical: String, path: String) in
            let canonical = gen.pick(["https://api.groq.com/openai/v1", "http://localhost:11434/v1", "https://x.ai", "http://127.0.0.1:1234/v1"])
            let base = Words.whitespace(&gen) + canonical + String(repeating: "/", count: gen.int(0...3)) + Words.whitespace(&gen)
            return (base, canonical, gen.pick(["models", "chat/completions"]))
        }) { input in
            OpenAICompatibleBackend.endpoint(input.base, input.path)?.absoluteString == input.canonical + "/" + input.path
        }
    }

    @Test func blankBaseURLGivesNoEndpoint() {
        forAll({ gen in Words.whitespace(&gen) + String(repeating: "/", count: gen.int(0...3)) + Words.whitespace(&gen) }) { base in
            OpenAICompatibleBackend.endpoint(base, "models") == nil
        }
    }
}

// MARK: - Loopback sign-in callback (b3064ed: parsesCallbackRequests, a browser also asks for /favicon.ico)

nonisolated struct LoopbackServerProperties {
    /// Only a GET to the callback path completes the sign-in. Other requests (such as /favicon.ico,
    /// which a browser sends to the same server) do not, and the query values come back decoded.
    @Test func onlyAGetToTheCallbackPathCompletesTheSignIn() {
        forAll({ gen -> (request: String, method: String, path: String, items: [URLQueryItem]) in
            let method = gen.pick(["GET", "GET", "POST", "HEAD"])
            let path = gen.pick(["/callback", "/callback", "/favicon.ico", "/", "/callback/", "/callbackx", "/Callback", "/apple-touch-icon.png"])
            let items = gen.array(limit: 4) { gen in
                URLQueryItem(name: gen.pick(["code", "state", "error", "x"]),
                             value: gen.string(["a", "Z", "0", " ", "é", "日", "-", "_", ".", "~", "/", "?", ":"], limit: 12))
            }
            var components = URLComponents()
            components.path = path
            components.queryItems = items.isEmpty ? nil : items
            let request = "\(method) \(components.string!) HTTP/1.1\r\nHost: localhost:5000\r\nAccept: */*\r\n\r\n"
            return (request, method, path, items)
        }) { input in
            let query = LoopbackServer.query(fromRequest: input.request, path: "/callback")
            guard input.method == "GET", input.path == "/callback" else { return query == nil }
            return query == Dictionary(input.items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
        }
    }
}

// MARK: - Device flow (b3064ed: "GitHub sends pending errors with HTTP 200")

nonisolated struct DeviceFlowProperties {
    /// The `error` field wins over the HTTP status, for all statuses.
    @Test func errorFieldWinsOverHTTPStatus() {
        let expected: [String: DevicePollResult] = [
            "authorization_pending": .pending, "slow_down": .slowDown, "access_denied": .denied, "expired_token": .expired,
        ]
        forAll({ gen -> (status: Int, error: String, description: String?) in
            let error = gen.pick(Array(expected.keys) + ["invalid_grant", "unsupported_grant_type"])
            return (gen.int(100...599), error, gen.bool() ? "Desc " + anyText(&gen) : nil)
        }) { input in
            var object: [String: Any] = ["error": input.error, "access_token": "should-not-be-used"]
            if let description = input.description { object["error_description"] = description }
            let result = DeviceFlow.classify(status: input.status, body: try! JSONSerialization.data(withJSONObject: object))
            return result == expected[input.error] ?? .failure(input.description ?? input.error)
        }
    }

    @Test func tokensAreAcceptedOnlyWithSuccessStatus() {
        forAll({ gen in gen.int(100...599) }) { status in
            let now = Date(timeIntervalSince1970: 1_000)
            let body = Data(#"{"access_token":"a","refresh_token":"r","expires_in":60}"#.utf8)
            let result = DeviceFlow.classify(status: status, body: body, now: now)
            return (200..<300).contains(status)
                ? result == .success(OAuthTokens(accessToken: "a", refreshToken: "r", expiresAt: now.addingTimeInterval(60)))
                : result == .failure("The sign-in server sent HTTP error \(status).")
        }
    }
}

// MARK: - Secret store (96a57fb: "Keep API keys in a private 0600 file so Settings opens without a password prompt")

nonisolated struct SecretStoreProperties {
    private enum Operation: CustomStringConvertible {
        case save(String, String)
        case delete(String)

        var description: String {
            switch self {
            case .save(let account, let value): "save(\(account.debugDescription), \(value.debugDescription))"
            case .delete(let account): "delete(\(account.debugDescription))"
            }
        }
    }

    private static let accounts = ["gemini", "openrouter", "nous.oauth", "a b", "ключ", "👋"]

    /// Any series of saves and deletes acts like a dictionary. The file stays owner-only (0600),
    /// the folder stays 0700, and no temporary files stay in the folder.
    @Test func storeActsLikeAPrivateDictionary() throws {
        forAll(iterations: 40, { gen in
            gen.array(limit: 15) { gen -> Operation in
                gen.bool(0.75)
                    ? .save(gen.pick(Self.accounts), gen.bool(0.1) ? "" : anyText(&gen) + "k")
                    : .delete(gen.pick(Self.accounts))
            }
        }) { operations in
            let dir = FileManager.default.temporaryDirectory.appending(path: "lexa-secrets-\(UUID().uuidString)")
            let file = dir.appending(path: "secrets.json")
            defer { try? FileManager.default.removeItem(at: dir) }

            var model: [String: String] = [:]
            for operation in operations {
                switch operation {
                case .save(let account, let value):
                    Keychain.saveLocal(value, for: account, to: file)
                    model[account] = value.isEmpty ? nil : value
                case .delete(let account):
                    Keychain.saveLocal("", for: account, to: file)
                    model[account] = nil
                }
                guard Self.accounts.allSatisfy({ Keychain.readLocal($0, from: file) == model[$0] }) else { return false }
            }
            guard !operations.isEmpty else { return true }
            let fileMode = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.posixPermissions] as? Int
            let dirMode = (try? FileManager.default.attributesOfItem(atPath: dir.path))?[.posixPermissions] as? Int
            let contents = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
            return fileMode == 0o600 && dirMode == 0o700 && contents == ["secrets.json"]
        }
    }
}

// MARK: - Saved model migration (b3064ed: "Old saved ChatGPT and Claude models are cleared once")

/// Preferences is main-actor isolated, so only this suite stays on the main actor. It is short.
struct ModelMigrationProperties {
    /// Saved ChatGPT and Claude models are cleared one time only. Other saved models never change,
    /// and a model that the user selects after the migration stays after each relaunch.
    @Test func oldSubscriptionModelsAreClearedExactlyOnce() throws {
        forAll(iterations: 60, { gen -> (saved: [String: String], version: Int?, choice: String, launches: Int) in
            let ids = gen.subset([Provider.claude.id, Provider.codex.id, Provider.groq.id, Provider.gemini.id, Provider.ollama.id])
            let saved = Dictionary(uniqueKeysWithValues: ids.map { ($0, gen.pick(["", "haiku", "gpt-5.4-mini", "llama3.2", "x"])) })
            return (saved, gen.pick([nil, 0, 1, 2, 3]), gen.pick(["haiku", "sonnet", "fable"]), gen.int(1...4))
        }) { input in
            let suite = "lexa.tests.migration.\(UUID().uuidString)"
            guard let defaults = UserDefaults(suiteName: suite) else { return false }
            defer { defaults.removePersistentDomain(forName: suite) }
            defaults.set(input.saved, forKey: "models")
            if let version = input.version { defaults.set(version, forKey: "modelDefaultsVersion") }

            let first = Preferences(defaults: defaults)
            var expected = input.saved
            if (input.version ?? 0) < 2 {
                expected[Provider.claude.id] = nil
                expected[Provider.codex.id] = nil
            }
            guard first.models == expected else { return false }

            first.models[Provider.claude.id] = input.choice
            for _ in 0..<input.launches {
                guard Preferences(defaults: defaults).model(for: .claude) == input.choice else { return false }
            }
            return true
        }
    }
}

// MARK: - Terminal selection (96a57fb: "Improve text selection in terminals")

nonisolated struct TextBridgeProperties {
    private static let graphemes = ["a", "Z", " ", "\n", "👋", "👨‍👩‍👧", "é", "e\u{301}", "日本", "🇺🇸", "1"]

    /// Accessibility gives UTF-16 offsets. A range on character boundaries gives exactly those characters,
    /// also with emoji and combining marks.
    @Test func utf16RangesSliceTheSameCharacters() {
        forAll({ gen -> (text: String, start: Int, end: Int) in
            let characters = gen.array(limit: 15) { $0.pick(Self.graphemes) }
            let start = gen.int(0...characters.count)
            return (characters.joined(), start, gen.int(start...characters.count))
        }) { input in
            let characters = Array(input.text)
            let expected = String(characters[input.start..<input.end])
            let location = String(characters[..<input.start]).utf16.count
            let slice = TextBridge.sliceUTF16(input.text, location: location, length: expected.utf16.count)
            return expected.isEmpty ? slice == nil : slice == expected
        }
    }

    /// A range outside the text gives nil, and a range inside it gives text of the same UTF-16 length.
    @Test func outOfRangeSlicesGiveNil() {
        forAll({ gen -> (text: String, location: Int, length: Int) in
            (gen.array(limit: 10) { $0.pick(Self.graphemes) }.joined(), gen.int(-5...40), gen.int(-5...40))
        }) { input in
            let count = input.text.utf16.count
            let slice = TextBridge.sliceUTF16(input.text, location: input.location, length: input.length)
            let valid = input.location >= 0 && input.length > 0 && input.location + input.length <= count
            return valid ? slice?.utf16.count == input.length : slice == nil
        }
    }

    /// Only Option, Control, and Shift held from the shortcut block a synthetic ⌘C.
    /// Command, Caps Lock, Fn, and the numeric keypad flag do not.
    @Test func onlyOptionControlAndShiftConflict() {
        let all: [CGEventFlags] = [.maskAlternate, .maskControl, .maskShift, .maskCommand, .maskAlphaShift,
                                   .maskSecondaryFn, .maskNumericPad, .maskHelp]
        forAll({ gen in gen.subset(all) }) { held in
            let flags = held.reduce(into: CGEventFlags()) { $0.insert($1) }
            let conflicts = held.contains(.maskAlternate) || held.contains(.maskControl) || held.contains(.maskShift)
            return TextBridge.hasConflictingModifiers(flags) == conflicts
        }
    }
}
