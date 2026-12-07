import AppKit
import Observation

/// Coordinates hotkey → capture selection → LLM → suggestion panel → replace.
@Observable
final class AppState {
    enum Phase: Equatable {
        case idle
        case needsAccessibility
        case noSelection
        case ready
        case working
        case done
        case failed(String)
    }

    let preferences = Preferences()
    let updater = Updater()
    let usage = UsageTracker()
    var phase: Phase = .idle
    var action: WritingAction = .fix
    var original = ""
    /// The streamed text with reasoning removed, as the popup shows it. Updated at most once per frame.
    private(set) var liveText = ""
    var result = ""
    var segments: [DiffSegment] = []
    var lastUsage: TokenUsage?
    var clipboardCandidate: String?
    var showChanges = true
    var copied = false
    var accessibilityGranted = Accessibility.isTrusted
    var hotKeyRegistered = true

    @ObservationIgnored private let bridge = TextBridge()
    @ObservationIgnored private let hotKeys = HotKeyManager()
    @ObservationIgnored private lazy var panel = SuggestionPanelController(state: self)
    @ObservationIgnored private lazy var settingsWindow = SettingsWindowController(state: self)
    @ObservationIgnored private lazy var setupWindow = SetupWindowController(state: self)
    /// Set while the popup shows the sample text of the setup window. Then Replace gives the result
    /// to the setup window, and Lexa does not paste into another app.
    @ObservationIgnored private var sampleReplace: ((String) -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var apiKeys: [String: String] = [:]
    /// True while a capture reads the selection. A capture takes a snapshot of the clipboard,
    /// sends ⌘C, and restores the snapshot. Two captures at the same time can take each other's
    /// copied text as "the clipboard of the user", so a hotkey press during a capture does nothing.
    @ObservationIgnored private var isCapturing = false
    /// Raw model output. Not observed: streaming updates reach the view through `liveText`.
    @ObservationIgnored private var output = ""
    @ObservationIgnored private var lastPublish = ContinuousClock.now - .seconds(1)
    @ObservationIgnored private var publishTask: Task<Void, Never>?
    /// Fast providers send hundreds of chunks each second. The popup redraws at most this often.
    private static let streamFrame: Duration = .milliseconds(33)

    var provider: Provider { preferences.provider }
    var model: String { preferences.model(for: provider) }
    var isUnchanged: Bool { phase == .done && result == original }
    var hasSelection: Bool { !original.isEmpty }

    var providerSummary: String {
        let model = model.isEmpty ? "default model" : model
        return "\(provider.name) · \(model)"
    }

    func start() {
        hotKeys.onPress = { [weak self] in self?.checkSelection() }
        registerHotKey()
        updater.setAutomatic(preferences.findUpdates)
        if !preferences.hasCompletedSetup {
            preferences.hasCompletedSetup = true
            showSetup()
        }
        // Build the popup and find the CLI after launch, so the first shortcut press does not wait for them.
        Task {
            panel.prepare()
            if provider.isCLI {
                let name = provider.executable, path = preferences.cliPath(for: provider)
                Task.detached(priority: .utility) { _ = await CLILocator.locate(name, override: path) }
            }
        }
        #if DEBUG
        if CommandLine.arguments.contains("--setup") { showSetup() }
        if let index = CommandLine.arguments.firstIndex(of: "--demo") {
            let next = CommandLine.arguments.dropFirst(index + 1).first.flatMap { $0.hasPrefix("--") ? nil : $0 }
            let text = next ?? "Their going to the libary tomorow, and they wants me to come to."
            original = text
            panel.show()
            run(preferences.defaultAction)
        }
        #endif
    }

    // MARK: - Hotkey

    func registerHotKey() {
        hotKeyRegistered = hotKeys.register(preferences.hotKey)
    }

    func suspendHotKey() {
        hotKeys.unregister()
    }

    // MARK: - Flow

    func checkSelection(fromMenu: Bool = false) {
        guard !isCapturing else { return }
        isCapturing = true
        Task {
            defer { isCapturing = false }
            await captureAndRun(delay: fromMenu ? .milliseconds(200) : .zero)
        }
    }

    private func captureAndRun(delay: Duration) async {
        task?.cancel()
        preconnect()
        if panel.isVisible {
            panel.close()
            try? await Task.sleep(for: .milliseconds(120))
        }
        if delay > .zero { try? await Task.sleep(for: delay) }

        accessibilityGranted = Accessibility.isTrusted
        guard accessibilityGranted else {
            reset(phase: .needsAccessibility)
            panel.show()
            return
        }
        guard let text = await bridge.captureSelection(),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            reset(phase: .noSelection)
            let clip = NSPasteboard.general.string(forType: .string)
            clipboardCandidate = clip.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
            panel.show()
            return
        }
        reset(phase: .ready)
        original = text
        panel.show()
        if preferences.autoRun { run(preferences.defaultAction) }
    }

    /// Opens the connection to the provider while Lexa reads the selection. Then the request does not wait
    /// for DNS, TCP, and TLS.
    private func preconnect() {
        let provider = provider
        guard provider.kind == .openAICompatible, provider.group != .local else { return }
        OpenAICompatibleBackend.preconnect(baseURL: preferences.baseURL(for: provider))
    }

    func useClipboard() {
        guard let text = clipboardCandidate,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }
        reset(phase: .ready)
        original = text
        if preferences.autoRun { run(preferences.defaultAction) }
    }

    func run(_ action: WritingAction) {
        guard hasSelection else { return }
        task?.cancel()
        self.action = action
        clearStream()
        result = ""
        segments = []
        lastUsage = nil
        copied = false
        phase = .working

        let currentProvider = provider
        let currentModel = model
        let backend = makeBackend(for: currentProvider)
        let request = PromptBuilder.request(action: action, text: original, model: currentModel)
        let original = original
        task = Task {
            do {
                var reportedUsage: TokenUsage?
                // Not a plain `for try await`: after a cancel the stream still gives its buffered
                // updates, which then went into the output of the run that replaced this one.
                try await backend.stream(request).forEachUpdate { update in
                    switch update {
                    case .append(let text): receive(text, replacing: false)
                    case .replace(let text): receive(text, replacing: true)
                    case .usage(let u): reportedUsage = u
                    }
                }
                publishStream()
                let cleaned = ResponseCleaner.clean(output, original: original)
                guard !cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw LLMError("The model sent an empty result. Try again, or select a different model.")
                }
                result = cleaned
                segments = action.showsDiff ? TextDiff.diff(original, cleaned) : []
                phase = .done

                if let reportedUsage {
                    lastUsage = reportedUsage
                    let finalUsage: TokenUsage
                    if reportedUsage.costUSD == nil {
                        let pricing = await ModelCatalog.shared.pricing(for: currentModel, provider: currentProvider)
                        finalUsage = reportedUsage.withEstimatedCost(pricing)
                    } else {
                        finalUsage = reportedUsage
                    }
                    if !Task.isCancelled { lastUsage = finalUsage }
                    usage.record(finalUsage, providerID: currentProvider.id)
                }
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                phase = .failed(error.localizedDescription)
            }
        }
    }

    func retry() {
        run(action)
    }

    func replace() {
        guard phase == .done, !isUnchanged else { return }
        let text = result
        let sampleReplace = sampleReplace
        closePanel()
        if let sampleReplace {
            sampleReplace(text)
        } else {
            Task { await bridge.replaceSelection(with: text) }
        }
    }

    /// Shows the popup for text from the setup window, with no selection in another app.
    /// Accessibility is not necessary, so the user can try the provider before they give access.
    func trySample(_ text: String, onReplace: @escaping (String) -> Void) {
        guard !isCapturing, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        task?.cancel()
        reset(phase: .ready)
        original = text
        sampleReplace = onReplace
        preconnect()
        panel.show()
        run(preferences.defaultAction)
    }

    func copyResult() {
        guard phase == .done else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(result, forType: .string)
        copied = true
    }

    func closePanel() {
        task?.cancel()
        task = nil
        panel.close()
        reset(phase: .idle)
    }

    private func reset(phase: Phase) {
        self.phase = phase
        original = ""
        clearStream()
        result = ""
        segments = []
        lastUsage = nil
        clipboardCandidate = nil
        copied = false
        sampleReplace = nil
    }

    // MARK: - Streaming

    private func receive(_ text: String, replacing: Bool) {
        if replacing { output = text } else { output += text }
        if ContinuousClock.now - lastPublish >= Self.streamFrame {
            publishStream()
        } else if publishTask == nil {
            let deadline = lastPublish + Self.streamFrame
            publishTask = Task { [weak self] in
                try? await Task.sleep(until: deadline)
                guard !Task.isCancelled else { return }
                self?.publishStream()
            }
        }
    }

    private func publishStream() {
        publishTask?.cancel()
        publishTask = nil
        lastPublish = .now
        let live = ResponseCleaner.trimmed(ResponseCleaner.stripThinking(output))
        if live != liveText { liveText = live }
    }

    private func clearStream() {
        publishTask?.cancel()
        publishTask = nil
        output = ""
        liveText = ""
        lastPublish = .now - .seconds(1)
    }

    // MARK: - Settings & permissions

    func showSettings(tab: SettingsTab? = nil) {
        closePanel()
        settingsWindow.show(tab: tab)
    }

    func showSetup() {
        closePanel()
        setupWindow.show()
    }

    /// True when the selected provider has what it needs for a request: a key, a sign-in, or nothing.
    /// For a CLI provider Lexa cannot see the sign-in of the CLI, so the answer is true.
    var providerIsReady: Bool {
        switch provider.kind {
        case .appleOnDevice:
            AppleOnDeviceBackend.isAvailable
        case .openAICompatible:
            !provider.needsKey || !apiKey(for: provider).isEmpty
                || (provider.signIn.contains(.nousPortal) && NousOAuth.isSignedIn)
        case .claudeCLI, .codexCLI, .geminiCLI:
            true
        }
    }

    func findUpdates() {
        showSettings(tab: .general)
        Task { await updater.find() }
    }

    func installUpdate() {
        if updater.isHomebrewInstall {
            showSettings(tab: .general)
        } else {
            updater.install()
        }
    }

    func requestAccessibility() {
        closePanel()
        Accessibility.request()
    }

    func refreshAccessibility() {
        let granted = Accessibility.isTrusted
        if granted != accessibilityGranted { accessibilityGranted = granted }
    }

    func apiKey(for provider: Provider) -> String {
        if let cached = apiKeys[provider.id] { return cached }
        let value = Keychain.read(provider.id) ?? ""
        apiKeys[provider.id] = value
        return value
    }

    func setAPIKey(_ value: String, for provider: Provider) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard apiKey(for: provider) != trimmed else { return }
        apiKeys[provider.id] = trimmed
        Keychain.save(trimmed, for: provider.id)
    }

    func makeBackend(for provider: Provider) -> any LLMBackend {
        let model = preferences.model(for: provider)
        switch provider.kind {
        case .openAICompatible:
            var backend = OpenAICompatibleBackend(provider: provider, baseURL: preferences.baseURL(for: provider),
                                                  apiKey: apiKey(for: provider), model: model)
            if provider.signIn.contains(.nousPortal), NousOAuth.isSignedIn {
                backend.tokenProvider = { try await NousSession.shared.accessToken() }
            }
            return backend
        case .claudeCLI:
            return ClaudeCodeBackend(model: model, pathOverride: preferences.cliPath(for: provider))
        case .codexCLI:
            return CodexBackend(model: model, pathOverride: preferences.cliPath(for: provider))
        case .geminiCLI:
            return GeminiCLIBackend(model: model, pathOverride: preferences.cliPath(for: provider))
        case .appleOnDevice:
            return AppleOnDeviceBackend()
        }
    }
}
