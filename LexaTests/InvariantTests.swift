import Foundation
import Testing
@testable import Lexa

// Tests for invariants that the code depends on but did not state (see docs/INVARIANTS.md).
// The random tests use `forAll` from PropertyTesting.swift.

private nonisolated let textPieces = [
    "the", "cat", "teh", "dog", "a", " ", "  ", "\n", "\t", "\r\n", ".", ",", "!", "'", "\u{2019}", "-",
    "猫", "ねこ", "é", "e\u{301}", "👍", "👨‍👩‍👧", "\u{2028}", "_", "42", "\"", "\u{201C}", "\u{201D}",
]

nonisolated struct TextDiffInvariantTests {
    /// Every change to a non-whitespace character is highlighted. A change to whitespace only is
    /// drawn as unchanged text (by design: it is noise in a word diff). The text is still exact,
    /// because the view draws `newText(segments)`, which is always the new text.
    @Test func everyNonWhitespaceChangeIsHighlighted() {
        forAll({ gen in (gen.string(textPieces, limit: 12), gen.string(textPieces, limit: 12)) }) { old, new in
            let visible = { (text: String) in text.filter { !$0.isWhitespace } }
            return TextDiff.isUnchanged(TextDiff.diff(old, new)) == (visible(old) == visible(new))
        }
    }

    @Test func tokensJoinToTheInput() {
        forAll({ gen in gen.string(textPieces, limit: 12) }) { text in
            let tokens = TextDiff.tokenize(text)
            return tokens.joined() == text && !tokens.contains("")
        }
    }
}

nonisolated struct SemanticVersionInvariantTests {
    /// `<` must be a strict weak order (Updater compares versions, and sorting depends on it).
    @Test func lessThanIsAStrictWeakOrder() {
        func version(_ gen: inout Gen) -> SemanticVersion {
            SemanticVersion((0..<gen.int(1...4)).map { _ in String(gen.int(0...3)) }.joined(separator: "."))!
        }
        forAll({ gen -> [SemanticVersion] in [version(&gen), version(&gen), version(&gen)] }) { v in
            let (a, b, c) = (v[0], v[1], v[2])
            let irreflexive: Bool = !(a < a)
            let asymmetric: Bool = !(a < b) || !(b < a)
            let transitive: Bool = !(a < b && b < c) || a < c
            let equalityTransitive: Bool = !(a == b && b == c) || a == c
            let total: Bool = a < b || b < a || a == b
            return irreflexive && asymmetric && transitive && equalityTransitive && total
        }
    }

    @Test func parsingIgnoresOnlyPrefixAndSuffix() {
        #expect(SemanticVersion("1.2.+3") == nil)
        #expect(SemanticVersion("1..2") == nil)
        #expect(SemanticVersion("1.2.") == nil)
        #expect(SemanticVersion("v") == nil)
        #expect(SemanticVersion("99999999999999999999.0") == nil)
        #expect(SemanticVersion(" v1.2.3+build.7 ")?.description == "1.2.3")
    }
}

nonisolated struct ResponseCleanerInvariantTests {
    /// If the model sends the original text back, the result is the original text: the panel shows
    /// "no changes" and Replace does nothing. BugFixPropertyTests has the same property for quotes,
    /// fences, and preambles; this one adds the tags that the cleaner removes.
    @Test func cleaningTheOriginalGivesTheOriginal() {
        let pieces = [
            "Sure: ", "Agenda:", "\n", " ", "\t", "\"", "word", ".", "```", "<text>", "</text>",
            "<think>", "</think>", "<thinking>", "</thinking>", "<reasoning>", "</reasoning>", "x",
        ]
        forAll(iterations: 2_000, { gen in gen.string(pieces, limit: 8) + "z" }) { original in
            ResponseCleaner.clean(original, original: original) == original
        }
    }

    // Counterexamples to the invariant above in the earlier version: each one lost text of the user.
    @Test func keepsThinkingTagsThatAreInTheOriginal() {
        let original = "Use the <think> tag to start the reasoning."
        #expect(ResponseCleaner.clean(original, original: original) == original)
        let block = "Models write <think>notes</think> before the answer."
        #expect(ResponseCleaner.clean(block, original: block) == block)
        let start = "<reasoning>is a tag</reasoning> in the API."
        #expect(ResponseCleaner.clean(start, original: start) == start)
    }

    @Test func stillRemovesLeadingReasoningWhenTheOriginalMentionsTags() {
        let original = "Use the <think> tag."
        #expect(ResponseCleaner.clean("<think>The user wants…</think>\n" + original, original: original) == original)
    }

    @Test func keepsTextTagsThatAreInTheOriginal() {
        let original = "<text>Hello</text>"
        #expect(ResponseCleaner.clean(original, original: original) == original)
    }

}

nonisolated struct LineSplitterInvariantTests {
    /// Split at LF only, in any chunking. JSON allows U+2028, U+2029 and U+0085 unescaped in a
    /// string; `bytes.lines` splits there, and both halves of the SSE line were lost.
    @Test func splitsOnlyAtLineFeedForEveryChunking() {
        let pieces = ["a", "{\"t\":\"", "\u{2028}", "\u{2029}", "\u{85}", "\u{0B}", "\u{0C}", "\r", "é", "猫", "👍", "\n", "\r\n"]
        forAll({ gen in (gen.string(pieces, limit: 16), gen.array(count: 64) { $0.int(1...5) }) }) { text, chunkSizes in
            // Split the bytes, not the Characters: "\r\n" is one Character.
            var expected = Array(text.utf8).split(separator: 0x0A, omittingEmptySubsequences: false).map {
                String(decoding: $0.last == 0x0D ? $0.dropLast() : $0[...], as: UTF8.self)
            }
            if text.utf8.last == 0x0A || text.isEmpty { expected.removeLast() }

            let bytes = Array(text.utf8)
            var splitter = LineSplitter()
            var lines: [String] = []
            var index = 0
            var chunk = 0
            while index < bytes.count {
                let size = chunkSizes[chunk % chunkSizes.count]
                lines += splitter.push(bytes[index..<min(index + size, bytes.count)])
                index += size
                chunk += 1
            }
            if let last = splitter.finish() { lines.append(last) }
            return lines == expected
        }
    }

    @Test func asyncLinesMatchTheSplitter() async throws {
        let text = "data: {\"choices\":[{\"delta\":{\"content\":\"one\u{2028}two\"}}]}\r\n\r\ndata: [DONE]"
        let bytes = AsyncStream<UInt8> { continuation in
            for byte in text.utf8 { continuation.yield(byte) }
            continuation.finish()
        }
        var lines: [String] = []
        for try await line in bytes.jsonLines { lines.append(line) }
        #expect(lines == ["data: {\"choices\":[{\"delta\":{\"content\":\"one\u{2028}two\"}}]}", "", "data: [DONE]"])
        #expect(OpenAIStreamParser.parse(line: lines[0]) == .delta("one\u{2028}two"))
    }

    @Test func claudeEventWithLineSeparatorIsParsedWhole() async throws {
        let event = #"{"type":"result","subtype":"success","result":"Line one"# + "\u{2028}" + #"line two"}"#
        let cat = URL(fileURLWithPath: "/bin/cat")
        var lines: [String] = []
        for try await line in CLIRunner.lines(cat, [], stdin: event + "\n") { lines.append(line) }
        #expect(lines.count == 1)
        #expect(ClaudeStreamParser.parse(line: lines[0]) == .final("Line one\u{2028}line two"))
    }
}

nonisolated struct CLIRunnerInvariantTests {
    /// A task that is cancelled before the process starts must not start it.
    @Test func cancelledTaskDoesNotStartTheProcess() async throws {
        let marker = FileManager.default.temporaryDirectory.appending(path: "lexa-started-\(UUID().uuidString)")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await CLIRunner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "touch '\(marker.path)'; sleep 30"])
        }
        let start = Date()
        _ = await task.result
        try? await Task.sleep(for: .milliseconds(300))
        #expect(!FileManager.default.fileExists(atPath: marker.path))
        #expect(Date().timeIntervalSince(start) < 10)
        try? FileManager.default.removeItem(at: marker)
    }

    /// stdin and stdout are pipes with a small buffer. With a synchronous write before the read,
    /// a child that writes while it reads (here `cat`) blocked both sides when the text was large.
    @Test func largeInputThroughAnEchoingChildDoesNotDeadlock() async throws {
        let line = String(repeating: "x", count: 1_000)
        let input = Array(repeating: line, count: 1_000).joined(separator: "\n") + "\n"
        let result = try await CLIRunner.run(URL(fileURLWithPath: "/bin/cat"), [], stdin: input, timeout: .seconds(20))
        #expect(result.status == 0)
        #expect(result.stdout.count == input.count - 1)
    }

    @Test func childThatIgnoresStdinStillCompletes() async throws {
        let input = String(repeating: "y", count: 1_000_000)
        let result = try await CLIRunner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "echo done"], stdin: input, timeout: .seconds(20))
        #expect(result.stdout == "done")
    }

    @Test func lastLineWithoutNewlineIsKept() async throws {
        let result = try await CLIRunner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "printf 'a\\nb'"])
        #expect(result.stdout == "a\nb")
    }
}

nonisolated struct StreamCancellationInvariantTests {
    /// `AsyncThrowingStream` gives buffered elements after a cancel. This is why `forEachUpdate`
    /// checks for cancellation before each update.
    @Test func plainForAwaitSeesBufferedUpdatesAfterCancel() async {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: TextUpdate.self)
        continuation.yield(.append("late"))
        let seen = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var seen: [TextUpdate] = []
            do { for try await update in stream { seen.append(update) } } catch {}
            return seen
        }.value
        #expect(seen == [.append("late")])
    }

    @Test func forEachUpdateStopsAtCancel() async {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: TextUpdate.self)
        continuation.yield(.append("late"))
        let (seen, cancelled) = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var seen: [TextUpdate] = []
            do {
                try await stream.forEachUpdate { seen.append($0) }
                return (seen, false)
            } catch {
                return (seen, error is CancellationError)
            }
        }.value
        #expect(seen.isEmpty)
        #expect(cancelled)
    }

    @Test func updatesApplyInOrder() {
        let updates: [TextUpdate] = [.append("a"), .append("b"), .usage(TokenUsage(inputTokens: 1)), .replace("X"), .append("y")]
        #expect(updates.reduce("") { $1.applied(to: $0) } == "Xy")
    }
}

nonisolated struct NousSessionInvariantTests {
    nonisolated final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var _value: String?
        private var _refreshes = 0
        var value: String? { lock.withLock { _value } }
        var refreshes: Int { lock.withLock { _refreshes } }
        func set(_ v: String) { lock.withLock { _value = v.isEmpty ? nil : v } }
        func countRefresh() { lock.withLock { _refreshes += 1 } }
    }

    static func tokens(_ access: String, refresh: String?, expiresIn: TimeInterval) -> String {
        let tokens = OAuthTokens(accessToken: access, refreshToken: refresh, expiresAt: Date().addingTimeInterval(expiresIn))
        return String(decoding: try! JSONEncoder().encode(tokens), as: UTF8.self)
    }

    /// Nous refresh tokens are single-use: concurrent callers share one refresh.
    @Test func concurrentCallersShareOneRefresh() async throws {
        let box = Box()
        box.set(Self.tokens("old", refresh: "r1", expiresIn: 10))
        let session = NousSession(read: { box.value }, write: { box.set($0) }, refresher: { token in
            box.countRefresh()
            #expect(token == "r1")
            try await Task.sleep(for: .milliseconds(200))
            return OAuthTokens(accessToken: "new", refreshToken: "r2", expiresAt: Date().addingTimeInterval(3_600))
        })
        let results = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<8 { group.addTask { try await session.accessToken() } }
            var all: [String] = []
            for try await token in group { all.append(token) }
            return all
        }
        #expect(results == Array(repeating: "new", count: 8))
        #expect(box.refreshes == 1)
    }

    /// A refresh that waits until the test lets it complete, so the order of events is fixed.
    nonisolated final class Gate: Sendable {
        let started: AsyncStream<Void>
        let release: AsyncStream<Void>
        private let startedContinuation: AsyncStream<Void>.Continuation
        private let releaseContinuation: AsyncStream<Void>.Continuation
        init() {
            (started, startedContinuation) = AsyncStream.makeStream()
            (release, releaseContinuation) = AsyncStream.makeStream()
        }
        func refresher(returning access: String) -> NousSession.Refresher {
            { [self] _ in
                startedContinuation.yield()
                for await _ in release { break }
                return OAuthTokens(accessToken: access, refreshToken: "r2", expiresAt: Date().addingTimeInterval(3_600))
            }
        }
        func waitUntilStarted() async { for await _ in started { break } }
        func open() { releaseContinuation.yield() }
    }

    /// Counterexample in the earlier version: a sign-out during a refresh was undone when the
    /// refresh completed, so the user was signed in again.
    @Test func signOutDuringRefreshStaysSignedOut() async throws {
        let box = Box()
        box.set(Self.tokens("old", refresh: "r1", expiresIn: 10))
        let gate = Gate()
        let session = NousSession(read: { box.value }, write: { box.set($0) }, refresher: gate.refresher(returning: "new"))
        let request = Task { try await session.accessToken() }
        await gate.waitUntilStarted()
        await session.save(nil)
        gate.open()
        let result = await request.result
        #expect(throws: LLMError.self) { try result.get() }
        #expect(box.value == nil)
    }

    @Test func signInDuringRefreshKeepsTheNewSession() async throws {
        let box = Box()
        box.set(Self.tokens("old", refresh: "r1", expiresIn: 10))
        let gate = Gate()
        let session = NousSession(read: { box.value }, write: { box.set($0) }, refresher: gate.refresher(returning: "stale"))
        let request = Task { try await session.accessToken() }
        await gate.waitUntilStarted()
        let signedIn = OAuthTokens(accessToken: "fresh", refreshToken: "s1", expiresAt: Date().addingTimeInterval(3_600))
        await session.save(signedIn)
        gate.open()
        let token = try await request.value
        #expect(token == "fresh")
        let again = try await session.accessToken()
        #expect(again == "fresh")
    }

    @Test func rejectedRefreshSignsOut() async throws {
        let box = Box()
        box.set(Self.tokens("old", refresh: "r1", expiresIn: 10))
        let session = NousSession(read: { box.value }, write: { box.set($0) }, refresher: { _ in
            throw NousSession.RefreshRejected(message: NousSession.expiredMessage)
        })
        await #expect(throws: LLMError(NousSession.expiredMessage)) { try await session.accessToken() }
        #expect(box.value == nil)
    }
}

nonisolated struct FormEncodingInvariantTests {
    /// The body must contain only unreserved ASCII, "%XX", "=" and "&", and must decode to the form.
    @Test func encodingRoundTrips() {
        let pieces = ["a", "Z", "0", "-", ".", "_", "~", " ", "+", "&", "=", "%", "/", "é", "猫", "👍", "\n"]
        forAll({ gen in
            Dictionary(gen.array(limit: 4) { ($0.string(pieces, limit: 4) + "k", $0.string(pieces, limit: 6)) },
                       uniquingKeysWith: { first, _ in first })
        }) { form in
            let body = DeviceFlow.encode(form)
            let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~%=&")
            guard body.allSatisfy(allowed.contains) else { return false }
            var decoded: [String: String] = [:]
            for pair in body.split(separator: "&") {
                let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard parts.count == 2, let key = parts[0].removingPercentEncoding,
                      let value = parts[1].removingPercentEncoding else { return false }
                decoded[key] = value
            }
            return decoded == form
        }
    }

    @Test func nonASCIILettersArePercentEncoded() {
        #expect(DeviceFlow.encode(["name": "José"]) == "name=Jos%C3%A9")
    }
}

nonisolated struct UsageInvariantTests {
    /// Token counts come from the server. A large count trapped on `Int` overflow and stopped Lexa.
    @Test func hugeTokenCountsDoNotTrap() throws {
        let object = JSONLine.object(#"{"usage":{"input_tokens":9223372036854775807,"output_tokens":9223372036854775807,"cache_read_input_tokens":9223372036854775807,"cache_creation_input_tokens":1e30}}"#)!
        let usage = try #require(UsageParser.parse(object))
        #expect(usage.inputTokens <= TokenUsage.maxTokens)
        #expect(usage.totalTokens > 0)
        var totals = UsageTotals()
        for _ in 0..<10_000 { totals.add(usage) }
        #expect(totals.totalTokens > 0)
        totals.inputTokens = .max
        totals.add(usage)
        #expect(totals.inputTokens == .max)
        #expect(totals.totalTokens == .max)
    }

    @Test func tokenUsageInitInvariants() {
        let costs: [Double?] = [nil, 0, 1.5, -1, .nan, .infinity]
        forAll({ gen in
            TokenUsage(inputTokens: gen.int(Int.min...Int.max), outputTokens: gen.int(Int.min...Int.max),
                       cachedInputTokens: gen.int(Int.min...Int.max), costUSD: gen.pick(costs))
        }) { usage in
            (0...TokenUsage.maxTokens).contains(usage.inputTokens)
                && (0...TokenUsage.maxTokens).contains(usage.outputTokens)
                && (0...usage.inputTokens).contains(usage.cachedInputTokens)
                && (usage.costUSD.map { $0.isFinite && $0 >= 0 } ?? true)
        }
    }

    /// An estimate must be finite: JSONEncoder cannot write NaN or infinity, so the totals were
    /// never saved again after one such value.
    @Test func estimatedCostIsFinite() {
        let pricing = ModelPricing(promptPerToken: .greatestFiniteMagnitude, completionPerToken: 1, cacheReadPerToken: nil)
        let usage = TokenUsage(inputTokens: 1_000, outputTokens: 1).withEstimatedCost(pricing)
        #expect(usage.costUSD == nil)
        var totals = UsageTotals(costUSD: .greatestFiniteMagnitude)
        totals.add(TokenUsage(inputTokens: 1, costUSD: .greatestFiniteMagnitude))
        #expect(totals.costUSD.isFinite)
    }
}
