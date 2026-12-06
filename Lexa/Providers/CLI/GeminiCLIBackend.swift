import Foundation

/// Uses the user's own signed-in Gemini CLI (`gemini`, headless mode). Lexa never touches its credentials.
nonisolated struct GeminiCLIBackend: LLMBackend {
    let model: String
    let pathOverride: String

    static let missingMessage = "Lexa cannot find the Gemini CLI. Install it from geminicli.com. Or select its path in Settings."
    static let signInMessage = "The Gemini CLI is not signed in. In Terminal, type gemini. Then sign in with Google."

    /// The prompt goes to stdin. Without `--prompt`, the CLI reads stdin and operates in headless mode.
    /// The plan approval mode is read-only, so the model cannot change files or start commands.
    static func arguments(model: String) -> [String] {
        var arguments = [
            "--output-format", "stream-json",
            "--approval-mode", "plan",
            "--skip-trust",
        ]
        if !model.isEmpty { arguments += ["--model", model] }
        return arguments
    }

    static func prompt(_ request: LLMRequest) -> String {
        request.system + "\n\n" + request.user
    }

    func stream(_ request: LLMRequest) -> AsyncThrowingStream<TextUpdate, Error> {
        Self.makeStream { continuation in
            guard let executable = await CLILocator.locate("gemini", override: pathOverride) else {
                throw LLMError(Self.missingMessage)
            }
            let lines = CLIRunner.lines(executable, Self.arguments(model: request.model),
                                        stdin: Self.prompt(request), workingDirectory: CLILocator.workspace,
                                        isFinal: GeminiStreamParser.isResult)
            var lastError: String?
            var gotText = false
            do {
                for try await line in lines {
                    let parsed = GeminiStreamParser.parseLine(line)
                    if let usage = parsed.usage {
                        continuation.yield(.usage(usage))
                    }
                    switch parsed.event {
                    case .delta(let text):
                        continuation.yield(.append(text))
                        gotText = true
                    case .snapshot(let text), .final(let text):
                        continuation.yield(.replace(text))
                        gotText = true
                    case .error(let message): lastError = message
                    case .done, .ignore: continue
                    }
                }
            } catch let error as CLIProcessError {
                throw LLMError(Self.friendly(lastError ?? error.result.diagnostics))
            }
            if !gotText, let lastError { throw LLMError(Self.friendly(lastError)) }
        }
    }

    func test() async -> BackendStatus {
        guard await CLILocator.locate("gemini", override: pathOverride) != nil else {
            return .problem(Self.missingMessage)
        }
        do {
            let elapsed = try await ping(model: model)
            return .ready("Signed in. Time: \(elapsed).")
        } catch {
            return .problem(error.localizedDescription)
        }
    }

    func listModels() async throws -> [ModelInfo] {
        Provider.geminiCLI.suggestedModels.map { ModelInfo(id: $0) }
    }

    static func friendly(_ message: String) -> String {
        let lower = message.lowercased()
        if ["auth", "login", "log in", "sign in", "credentials", "unauthenticated", "api key"].contains(where: lower.contains) {
            return signInMessage
        }
        if lower.contains("quota") || lower.contains("rate limit") || lower.contains("429") {
            return "You are at the usage limit of your Gemini plan. \(message.prefix(200))"
        }
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "The Gemini CLI stopped, but it did not send an error message." : String(trimmed.suffix(400))
    }
}
