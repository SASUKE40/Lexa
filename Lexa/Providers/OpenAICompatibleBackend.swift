import Foundation
import os

nonisolated struct OpenAICompatibleBackend: LLMBackend {
    let provider: Provider
    let baseURL: String
    let apiKey: String
    let model: String
    /// Gives a fresh bearer token for each request (Nous Portal sign-in). Used instead of `apiKey`.
    var tokenProvider: (@Sendable () async throws -> String)?

    private var hasCredential: Bool { tokenProvider != nil || !apiKey.isEmpty }

    static func endpoint(_ baseURL: String, _ path: String) -> URL? {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty else { return nil }
        return URL(string: base + "/" + path)
    }

    private static let lastPreconnect = OSAllocatedUnfairLock(initialState: [String: ContinuousClock.Instant]())

    /// Sends a small HEAD request to the server, so that `URLSession.shared` has an open connection
    /// (DNS, TCP, and TLS done) when the chat request starts. It sends no credentials and no user text.
    static func preconnect(baseURL: String) {
        guard let url = endpoint(baseURL, ""), let host = url.host() else { return }
        let now = ContinuousClock.now
        let isRecent = lastPreconnect.withLock { last in
            if let previous = last[host], now - previous < .seconds(20) { return true }
            last[host] = now
            return false
        }
        guard !isRecent else { return }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "HEAD"
        URLSession.shared.dataTask(with: request).resume()
    }

    func stream(_ request: LLMRequest) -> AsyncThrowingStream<TextUpdate, Error> {
        Self.makeStream { continuation in
            let urlRequest = try await makeChatRequest(request, stream: true)
            let (bytes, response) = try await perform { try await URLSession.shared.bytes(for: urlRequest) }
            let http = response as? HTTPURLResponse
            let status = http?.statusCode ?? 0

            guard (200..<300).contains(status) else {
                var body = Data()
                for try await byte in bytes {
                    body.append(byte)
                    if body.count > 32_768 { break }
                }
                throw httpError(status: status, body: body, model: request.model)
            }

            let contentType = http?.value(forHTTPHeaderField: "Content-Type") ?? ""
            if contentType.contains("text/event-stream") {
                lines: for try await line in bytes.lines {
                    let parsed = OpenAIStreamParser.parseLine(line)
                    if let usage = parsed.usage {
                        continuation.yield(.usage(usage))
                    }
                    switch parsed.event {
                    case .delta(let text): continuation.yield(.append(text))
                    case .snapshot(let text), .final(let text): continuation.yield(.replace(text))
                    case .error(let message): throw LLMError(message)
                    case .done: break lines
                    case .ignore: continue
                    }
                }
            } else {
                var body = Data()
                for try await byte in bytes { body.append(byte) }
                if let usage = OpenAIStreamParser.parseUsage(body: body) {
                    continuation.yield(.usage(usage))
                }
                switch OpenAIStreamParser.parse(body: body) {
                case .final(let text), .snapshot(let text), .delta(let text): continuation.yield(.replace(text))
                case .error(let message): throw LLMError(message)
                case .done, .ignore: throw LLMError("The model sent an empty result.")
                }
            }
        }
    }

    func test() async -> BackendStatus {
        if provider.needsKey, !hasCredential { return .problem("Sign in, or add an API key.") }
        do {
            let elapsed = try await ping(model: model)
            return .ready("Connected. Time: \(elapsed).")
        } catch {
            return .problem(error.localizedDescription)
        }
    }

    func listModels() async throws -> [ModelInfo] {
        guard let url = Self.endpoint(baseURL, "models") else { throw LLMError("Set a base URL.") }
        var request = URLRequest(url: url, timeoutInterval: 20)
        try await applyHeaders(&request)
        async let fallbackDates: [String: ModelReleaseDate] = provider.id == Provider.gemini.id
            ? ModelCatalog.shared.googleReleaseDates()
            : [:]
        let (data, response) = try await perform { try await URLSession.shared.data(for: request) }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw httpError(status: status, body: data, model: "") }
        return ModelList.parse(data, providerID: provider.id, knownDates: await fallbackDates)
    }

    // MARK: - Helpers

    private func makeChatRequest(_ request: LLMRequest, stream: Bool) async throws -> URLRequest {
        guard let url = Self.endpoint(baseURL, "chat/completions") else { throw LLMError("Set a base URL for \(provider.name).") }
        guard !request.model.isEmpty else { throw LLMError("Select a model for \(provider.name) in Settings.") }
        if provider.needsKey, !hasCredential { throw LLMError("Sign in to \(provider.name) in Settings, or add an API key.") }

        var urlRequest = URLRequest(url: url, timeoutInterval: 120)
        urlRequest.httpMethod = "POST"
        try await applyHeaders(&urlRequest)
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [
            "model": request.model,
            "stream": stream,
            "temperature": request.temperature,
            "messages": [
                ["role": "system", "content": request.system],
                ["role": "user", "content": request.user],
            ],
        ]
        if stream, provider.supportsStreamUsageOption {
            body["stream_options"] = ["include_usage": true]
        }
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        return urlRequest
    }

    private func applyHeaders(_ request: inout URLRequest) async throws {
        let token = try await tokenProvider?() ?? apiKey
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        for (name, value) in provider.extraHeaders { request.setValue(value, forHTTPHeaderField: name) }
    }

    private func perform<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw CancellationError()
            case .cannotConnectToHost, .cannotFindHost, .networkConnectionLost:
                throw LLMError(provider.group == .local
                    ? "Lexa cannot connect to \(baseURL). Make sure that \(provider.name) is open."
                    : "Lexa cannot connect to \(provider.name).")
            case .notConnectedToInternet: throw LLMError("The Mac has no internet connection.")
            case .timedOut: throw LLMError("\(provider.name) did not send a result in the permitted time.")
            default: throw LLMError(error.localizedDescription)
            }
        }
    }

    private func httpError(status: Int, body: Data, model: String) -> LLMError {
        let detail = JSONLine.errorMessage(body)
            ?? String(data: body.prefix(300), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? ""
        let suffix = detail.isEmpty ? "" : " (\(detail))"
        switch status {
        case 401, 403: return LLMError("\(provider.name) did not accept the API key\(suffix).")
        case 402: return LLMError("Your \(provider.name) account has no credits. Select a free model\(suffix).")
        case 404: return LLMError("\(provider.name) does not have the model \"\(model)\"\(suffix).")
        case 429: return LLMError("You are at the rate limit of \(provider.name)\(suffix). Wait, then try again. Or select a different model.")
        default: return LLMError("\(provider.name) sent HTTP error \(status)\(suffix).")
        }
    }
}
