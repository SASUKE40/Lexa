import Foundation
import Testing
@testable import Lexa

struct CLIArgumentsTests {
    @Test func claudeRunsWithoutToolsOrSessions() {
        let args = ClaudeCodeBackend.arguments(system: "RULES", model: "opus")
        #expect(args.first == "-p")
        #expect(pair(args, "--tools") == "")
        #expect(pair(args, "--system-prompt") == "RULES")
        #expect(pair(args, "--output-format") == "stream-json")
        #expect(pair(args, "--model") == "opus")
        #expect(pair(args, "--effort") == "low")
        #expect(args.contains("--no-session-persistence"))
        #expect(args.contains("--strict-mcp-config"))
        #expect(!args.contains("--bare"))
    }

    @Test func claudeOmitsModelWhenEmpty() {
        #expect(!ClaudeCodeBackend.arguments(system: "x", model: "").contains("--model"))
    }

    @Test func codexRunsReadOnlyAndReadsPromptFromStdin() {
        let args = CodexBackend.arguments(model: "gpt-6.1-sol", workspace: "/tmp/w")
        #expect(args.first == "exec")
        #expect(args.last == "-")
        #expect(pair(args, "--sandbox") == "read-only")
        #expect(pair(args, "-C") == "/tmp/w")
        #expect(pair(args, "-m") == "gpt-6.1-sol")
        #expect(args.contains("--json"))
        #expect(args.contains("--ephemeral"))
        #expect(args.contains("approval_policy=\"never\""))
        #expect(!args.contains { $0.contains("dangerously") })
    }

    @Test func codexOmitsModelWhenEmpty() {
        #expect(!CodexBackend.arguments(model: "", workspace: "/tmp").contains("-m"))
    }

    @Test func geminiRunsReadOnlyAndHeadless() {
        let args = GeminiCLIBackend.arguments(model: "flash")
        #expect(pair(args, "--output-format") == "stream-json")
        #expect(pair(args, "--approval-mode") == "plan")
        #expect(pair(args, "--model") == "flash")
        #expect(args.contains("--skip-trust"))
        #expect(!args.contains("--prompt") && !args.contains("-p"))
        #expect(!args.contains("--yolo") && !args.contains("yolo"))
        #expect(!GeminiCLIBackend.arguments(model: "").contains("--model"))
    }

    @Test func userTextGoesThroughStdinNotArguments() {
        let request = PromptBuilder.request(action: .fix, text: "secret draft", model: "m")
        #expect(!ClaudeCodeBackend.arguments(system: request.system, model: request.model).joined().contains("secret draft"))
        #expect(CodexBackend.prompt(request).contains("<text>\nsecret draft\n</text>"))
        #expect(!GeminiCLIBackend.arguments(model: request.model).joined().contains("secret draft"))
        #expect(GeminiCLIBackend.prompt(request).contains("<text>\nsecret draft\n</text>"))
    }

    @Test func friendlyErrorsPointToSignIn() {
        #expect(ClaudeCodeBackend.friendly("Invalid API key · Please run /login") == ClaudeCodeBackend.signInMessage)
        #expect(CodexBackend.friendly("Not logged in") == CodexBackend.signInMessage)
        #expect(CodexBackend.friendly("model is not supported").contains("not supported"))
        #expect(GeminiCLIBackend.friendly("Please set an Auth method in your settings") == GeminiCLIBackend.signInMessage)
        #expect(GeminiCLIBackend.friendly("").contains("did not send"))
    }

    private func pair(_ args: [String], _ flag: String) -> String? {
        guard let index = args.firstIndex(of: flag), index + 1 < args.count else { return nil }
        return args[index + 1]
    }
}

struct CLIRunnerTests {
    @Test func streamsStdoutAndPassesStdin() async throws {
        let cat = URL(fileURLWithPath: "/bin/cat")
        var lines: [String] = []
        for try await line in CLIRunner.lines(cat, [], stdin: "one\ntwo\n") { lines.append(line) }
        #expect(lines == ["one", "two"])
    }

    @Test func nonZeroExitThrowsWithStderr() async {
        let sh = URL(fileURLWithPath: "/bin/sh")
        await #expect(throws: CLIProcessError.self) {
            for try await _ in CLIRunner.lines(sh, ["-c", "echo oops >&2; exit 3"]) {}
        }
        let result = try? await CLIRunner.run(sh, ["-c", "echo oops >&2; exit 3"])
        #expect(result?.status == 3)
        #expect(result?.stderr.contains("oops") == true)
    }

    @Test func timeoutTerminatesProcess() async {
        let start = Date()
        await #expect(throws: LLMError.self) {
            _ = try await CLIRunner.run(URL(fileURLWithPath: "/bin/sleep"), ["30"], timeout: .milliseconds(300))
        }
        #expect(Date().timeIntervalSince(start) < 5)
    }

    @Test func cancellationTerminatesProcess() async {
        let start = Date()
        let task = Task {
            try await CLIRunner.run(URL(fileURLWithPath: "/bin/sleep"), ["30"])
        }
        try? await Task.sleep(for: .milliseconds(200))
        task.cancel()
        _ = await task.result
        #expect(Date().timeIntervalSince(start) < 5)
    }

    @Test func finishesAtTheFinalLineWithoutWaitingForExit() async throws {
        let sh = URL(fileURLWithPath: "/bin/sh")
        let start = Date()
        var lines: [String] = []
        // The process sleeps for 20 seconds after the final line. The bound is wide because the shared CI
        // runners start processes slowly (a run took 3.1 seconds with a 3-second sleep), but it still
        // proves that the stream does not wait for the process to exit.
        for try await line in CLIRunner.lines(sh, ["-c", "echo one; echo done; sleep 20"], isFinal: { $0 == "done" }) {
            lines.append(line)
        }
        #expect(lines == ["one", "done"])
        #expect(Date().timeIntervalSince(start) < 10)
    }

    @Test func locatesSystemBinaries() async {
        #expect(await CLILocator.locate("sh")?.path.hasSuffix("/sh") == true)
        #expect(await CLILocator.locate("definitely-not-a-real-binary-lexa") == nil)
        #expect(await CLILocator.locate("x", override: "/bin/sh")?.path == "/bin/sh")
        #expect(await CLILocator.locate("x", override: "/nope/missing") == nil)
    }
}
