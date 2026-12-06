import Foundation

nonisolated struct LLMRequest: Sendable, Equatable {
    var system: String
    var user: String
    var temperature: Double
    var model: String
}

nonisolated enum TextUpdate: Sendable, Equatable {
    case append(String)
    case replace(String)
    case usage(TokenUsage)
}

nonisolated enum BackendStatus: Sendable, Equatable {
    case ready(String)
    case problem(String)
}

nonisolated struct LLMError: LocalizedError, Sendable, Equatable {
    let message: String

    init(_ message: String) { self.message = message }

    var errorDescription: String? { message }
}

nonisolated protocol LLMBackend: Sendable {
    func stream(_ request: LLMRequest) -> AsyncThrowingStream<TextUpdate, Error>
    /// Verifies credentials / reachability for the Settings "Test" button.
    func test() async -> BackendStatus
    func listModels() async throws -> [ModelInfo]
}

nonisolated extension LLMBackend {
    /// Sends a tiny real request; returns how long the round trip took.
    func ping(model: String) async throws -> String {
        let clock = ContinuousClock()
        let start = clock.now
        var reply = ""
        let request = LLMRequest(system: "Reply with the single word OK.", user: "Ping", temperature: 0, model: model)
        try await stream(request).forEachUpdate { reply = $0.applied(to: reply) }
        if ResponseCleaner.stripThinking(reply).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw LLMError("The connection is good, but the model sent an empty result.")
        }
        let elapsed = clock.now - start
        return elapsed.formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 1)))
    }

    /// Runs `body` in a task whose lifetime is tied to the returned stream.
    static func makeStream(
        _ body: @escaping @Sendable (AsyncThrowingStream<TextUpdate, Error>.Continuation) async throws -> Void
    ) -> AsyncThrowingStream<TextUpdate, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await body(continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

nonisolated extension TextUpdate {
    /// The text after this update. `.usage` leaves the text as it is.
    func applied(to text: String) -> String {
        switch self {
        case .append(let more): text + more
        case .replace(let all): all
        case .usage: text
        }
    }
}

nonisolated extension AsyncThrowingStream where Element == TextUpdate, Failure == Error {
    /// Calls `body` for each update, and throws `CancellationError` as soon as the task is cancelled.
    ///
    /// A plain `for try await` is not enough: after a cancel, `AsyncThrowingStream` still gives
    /// the updates that are in its buffer. Without this check, a cancelled run can append its
    /// late text to the output of the run that replaced it.
    nonisolated(nonsending) func forEachUpdate(_ body: (TextUpdate) throws -> Void) async throws {
        for try await update in self {
            try Task.checkCancellation()
            try body(update)
        }
        try Task.checkCancellation()
    }
}
