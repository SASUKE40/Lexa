import Foundation

/// "Sign in with Nous Portal": device authorization that gives an inference token for the
/// Nous Portal subscription. Nous has no public client registration, so this uses the public
/// client ID of Hermes Agent (the Nous Research CLI). Nous can stop this at any time.
nonisolated enum NousOAuth {
    static let clientID = "hermes-cli"
    static let scope = "inference:invoke"
    static let deviceCodeURL = URL(string: "https://portal.nousresearch.com/api/oauth/device/code")!
    static let tokenURL = URL(string: "https://portal.nousresearch.com/api/oauth/token")!
    static let keychainAccount = "nous.oauth"

    static var isSignedIn: Bool { Keychain.read(keychainAccount) != nil }

    static func startSignIn() async throws -> DeviceAuthorization {
        try await DeviceFlow.requestAuthorization(url: deviceCodeURL, form: ["client_id": clientID, "scope": scope])
    }

    static func completeSignIn(_ authorization: DeviceAuthorization) async throws {
        let tokens = try await DeviceFlow.pollForTokens(url: tokenURL, form: ["client_id": clientID], authorization: authorization)
        // The user can press Cancel while the last poll is in flight.
        try Task.checkCancellation()
        await NousSession.shared.save(tokens)
    }

    static func signOut() async {
        await NousSession.shared.save(nil)
    }
}

/// Keeps the Nous tokens in the Keychain and refreshes the access token before it expires.
/// Nous refresh tokens are single-use, so only one refresh can run at a time.
///
/// Invariants:
/// - At most one refresh request is in flight. Callers that arrive during a refresh wait for it.
/// - A refresh that started before a sign-in or a sign-out never writes its result. Without
///   this, signing out during a refresh signs the user in again when the refresh completes.
actor NousSession {
    static let shared = NousSession()
    static let signInMessage = "Sign in to Nous Portal in Settings, or add an API key."
    static let expiredMessage = "Your Nous Portal session ended. Sign in again in Settings."

    typealias Refresher = @Sendable (String) async throws -> OAuthTokens

    private let read: @Sendable () -> String?
    private let write: @Sendable (String) -> Void
    private let refresher: Refresher
    private var refreshTask: Task<OAuthTokens, Error>?
    /// Changes on each sign-in and sign-out.
    private var generation = 0

    init(
        read: @escaping @Sendable () -> String? = { Keychain.read(NousOAuth.keychainAccount) },
        write: @escaping @Sendable (String) -> Void = { Keychain.save($0, for: NousOAuth.keychainAccount) },
        refresher: @escaping Refresher = { try await NousSession.refresh($0) }
    ) {
        self.read = read
        self.write = write
        self.refresher = refresher
    }

    /// Sign-in (tokens) or sign-out (nil). Ends the use of any refresh that is in flight.
    func save(_ tokens: OAuthTokens?) {
        generation += 1
        refreshTask = nil
        store(tokens)
    }

    func accessToken() async throws -> String {
        guard let tokens = load() else { throw LLMError(Self.signInMessage) }
        guard tokens.needsRefresh() else { return tokens.accessToken }
        if let refreshTask {
            let waitGeneration = generation
            let fresh = try await refreshTask.value
            // A sign-in or sign-out during the wait: use the tokens that are saved now.
            guard generation == waitGeneration else { return try await accessToken() }
            return fresh.accessToken
        }
        guard let refreshToken = tokens.refreshToken else {
            save(nil)
            throw LLMError(Self.expiredMessage)
        }

        let refresher = refresher
        let task = Task { try await refresher(refreshToken) }
        let startGeneration = generation
        refreshTask = task
        defer { if generation == startGeneration { refreshTask = nil } }
        do {
            var fresh = try await task.value
            guard generation == startGeneration else { return try await accessToken() }
            if fresh.refreshToken == nil { fresh.refreshToken = refreshToken }
            store(fresh)
            return fresh.accessToken
        } catch let error as RefreshRejected {
            if generation == startGeneration { save(nil) }
            throw LLMError(error.message)
        }
    }

    private func store(_ tokens: OAuthTokens?) {
        let json = tokens.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) }
        write(json ?? "")
    }

    private func load() -> OAuthTokens? {
        read().flatMap { try? JSONDecoder().decode(OAuthTokens.self, from: Data($0.utf8)) }
    }

    struct RefreshRejected: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func refresh(_ refreshToken: String) async throws -> OAuthTokens {
        let (status, data) = try await DeviceFlow.post(
            url: NousOAuth.tokenURL,
            form: ["grant_type": "refresh_token", "client_id": NousOAuth.clientID, "refresh_token": refreshToken],
            headers: ["x-nous-refresh-token": refreshToken]
        )
        if (200..<300).contains(status), let object = JSONLine.object(String(decoding: data, as: UTF8.self)),
           let tokens = OAuthTokens.parse(object) {
            return tokens
        }
        if (400..<500).contains(status) { throw RefreshRejected(message: expiredMessage) }
        throw LLMError(JSONLine.errorMessage(data) ?? "Nous Portal sent HTTP error \(status).")
    }
}
