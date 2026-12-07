import AppKit
import ServiceManagement
import SwiftUI

/// Native preferences window: toolbar tabs, sized to its content.
final class SettingsWindowController {
    private let state: AppState
    private var window: NSWindow?

    init(state: AppState) {
        self.state = state
    }

    func show(tab: SettingsTab? = nil) {
        if window == nil {
            let tabs = SettingsTabViewController()
            tabs.tabStyle = .toolbar
            tabs.addTab("Provider", symbol: "sparkles", ProviderSettingsView(state: state, preferences: state.preferences))
            tabs.addTab("Usage", symbol: "chart.bar", UsageSettingsView(usage: state.usage))
            tabs.addTab("General", symbol: "gearshape", GeneralSettingsView(state: state, preferences: state.preferences))
            let window = NSWindow(contentViewController: tabs)
            window.styleMask = [.titled, .closable]
            window.toolbarStyle = .preference
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        if let tab, let tabs = window?.contentViewController as? NSTabViewController {
            tabs.selectedTabViewItemIndex = tab.rawValue
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

enum SettingsTab: Int {
    case provider
    case usage
    case general
}

private final class SettingsTabViewController: NSTabViewController {
    func addTab(_ title: String, symbol: String, _ view: some View) {
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = [.preferredContentSize]
        controller.title = title
        let item = NSTabViewItem(viewController: controller)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        addTabViewItem(item)
    }

    /// Keeps the window hugging the selected tab as its content changes (e.g. switching provider).
    override func preferredContentSizeDidChange(for viewController: NSViewController) {
        super.preferredContentSizeDidChange(for: viewController)
        guard tabViewItems.indices.contains(selectedTabViewItemIndex),
              tabViewItems[selectedTabViewItemIndex].viewController === viewController,
              let window = view.window
        else { return }
        let size = viewController.preferredContentSize
        guard size.width > 0, size.height > 0 else { return }
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(frame, display: true, animate: window.isVisible)
    }
}

private extension View {
    func settingsPage() -> some View {
        formStyle(.grouped)
            .scrollDisabled(true)
            .frame(width: 520)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Provider

private struct ProviderSettingsView: View {
    let state: AppState
    @Bindable var preferences: Preferences
    @State private var apiKey = ""
    /// The key as Lexa last read or saved it. The field is saved only when it differs, so a field that
    /// shows an old value (the setup window saved a key while this window was open) does not erase the key.
    @State private var savedKey = ""
    @State private var fetchedModels: [ModelInfo] = []
    @State private var status: BackendStatus?
    @State private var isTesting = false
    @State private var isFetching = false
    @State private var fetchError: String?
    @State private var fetchTask: Task<Void, Never>?
    @State private var testTask: Task<Void, Never>?
    /// nil while searching, "" when not found.
    @State private var detectedCLI: String?

    private var provider: Provider { preferences.provider }

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    Picker("Provider", selection: $preferences.providerID) {
                        ForEach(ProviderGroup.allCases, id: \.self) { group in
                            Section(group.title) {
                                ForEach(Provider.all.filter { $0.group == group }) { provider in
                                    Text(provider.name).tag(provider.id)
                                }
                            }
                        }
                    }
                    .labelsHidden()
                } label: {
                    HStack(spacing: 8) {
                        ModelLogo(provider: provider, size: 18)
                        Text("Provider")
                    }
                }
            } footer: {
                Footer(provider.note)
            }

            if provider.isCLI {
                subscriptionSection
            } else {
                accountSection
            }
            if provider.kind != .appleOnDevice {
                modelSection
            }
            testSection
        }
        .settingsPage()
        .onAppear(perform: load)
        .onChange(of: preferences.providerID) { old, _ in
            saveKey(for: Provider.with(id: old))
            load()
        }
        .onChange(of: preferences.model(for: provider)) { status = nil }
        .task(id: apiKey) {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            saveKey(for: provider)
        }
        .task(id: "\(provider.id)|\(preferences.cliPath(for: provider))") {
            guard provider.isCLI else { return }
            detectedCLI = nil
            detectedCLI = await CLILocator.locate(provider.executable, override: preferences.cliPath(for: provider))?.path ?? ""
        }
        .onDisappear {
            fetchTask?.cancel()
            testTask?.cancel()
            saveKey(for: provider)
        }
    }

    // MARK: Sections

    @ViewBuilder
    private var accountSection: some View {
        let showsKey = provider.showsKeyField
        if showsKey || provider.allowsBaseURLEdit {
            Section {
                if !provider.signIn.isEmpty {
                    ProviderSignInView(state: state, provider: provider, apiKey: $apiKey, onSignedIn: test)
                }
                if showsKey {
                    SecureField("API Key", text: $apiKey,
                                prompt: Text(!provider.signIn.isEmpty ? "Or paste an API key" : provider.needsKey ? "Paste your key" : "Optional"))
                }
                if provider.allowsBaseURLEdit {
                    TextField("Base URL", text: binding(\.baseURLs, default: provider.baseURL),
                              prompt: Text("https://example.com/v1"))
                }
            } header: {
                Text("Account")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if let note = signInNote { Footer(note) }
                    if let url = provider.keyURL {
                        Link(keyLinkTitle, destination: url)
                            .font(.callout)
                    }
                }
            }
        }
    }

    private var subscriptionSection: some View {
        Section {
            LabeledContent("Sign in") {
                CopyableCode(text: signInCommand, helpText: "Copy the command")
            }
            LabeledContent("Command-line tool") {
                HStack(spacing: 8) {
                    switch detectedCLI {
                    case nil:
                        ProgressView().controlSize(.small)
                    case "":
                        Label("Not found", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    case let path?:
                        Text(abbreviate(path))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                            .help(path)
                    }
                    Button("Select…", action: chooseCLI)
                    if !preferences.cliPath(for: provider).isEmpty {
                        Button("Clear") { preferences.cliPaths[provider.id] = nil }
                    }
                }
            }
        } header: {
            Text("Account")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Footer("Lexa starts your signed-in \(provider.executable) CLI on this Mac. Lexa does not read the credentials of the CLI. Use this alternative only for your work, and obey the terms of your plan.")
                if let url = provider.keyURL {
                    Link("Install the \(provider.executable) CLI ↗", destination: url).font(.callout)
                }
            }
        }
    }

    private var modelSection: some View {
        Section {
            LabeledContent {
                HStack(spacing: 6) {
                    TextField("Model", text: binding(\.models, default: provider.defaultModel),
                              prompt: Text(provider.isCLI ? "Default" : "model-id"))
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                    ModelPicker(
                        providerID: provider.id,
                        models: modelChoices,
                        selection: preferences.model(for: provider),
                        canDownload: provider.canDownloadModels,
                        downloadOnOpen: fetchedModels.isEmpty,
                        isDownloading: isFetching,
                        error: fetchError,
                        onDownload: fetchModels,
                        onSelect: { preferences.models[provider.id] = $0 }
                    )
                }
            } label: {
                HStack(spacing: 8) {
                    ModelLogo(modelID: preferences.model(for: provider), providerID: provider.id, size: 18)
                    Text("Model")
                }
            }
        } header: {
            Text("Model")
        } footer: {
            if provider.isCLI {
                Footer("If this field is empty, the CLI uses its default model.")
            } else if isFetching {
                Footer("Lexa downloads the model list. Wait.")
            } else if !fetchedModels.isEmpty {
                Footer("\(fetchedModels.count) models are available. Click the arrows to find a model by name.")
            }
        }
    }

    private var testSection: some View {
        Section {
            HStack(spacing: 10) {
                switch status {
                case nil:
                    Text(isTesting ? "Wait for the test result." : "No test result.")
                        .foregroundStyle(.secondary)
                case .ready(let message):
                    Label {
                        Text(message)
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                case .problem(let message):
                    Label {
                        Text(message).textSelection(.enabled)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
                Spacer(minLength: 8)
                if isTesting { ProgressView().controlSize(.small) }
                Button("Connection Test", action: test)
                    .disabled(isTesting)
            }
        }
    }

    // MARK: Helpers

    private var signInNote: String? {
        if provider.signIn.contains(.openRouter) {
            return "The sign-in makes a new API key in your OpenRouter account. You can delete the key at openrouter.ai/keys."
        }
        if provider.signIn.contains(.nousPortal) {
            return "The Nous Portal sign-in uses the public client ID of Hermes Agent. Nous Research did not give Lexa permission for this sign-in, and it can stop at any time."
        }
        if provider.signIn.contains(.gitHubCLI) {
            return "The sign-in gives a GitHub token. Lexa keeps the token in a private file on this Mac."
        }
        return nil
    }

    private var signInCommand: String {
        switch provider.kind {
        case .claudeCLI: "claude auth login"
        case .geminiCLI: "gemini"
        default: "codex login"
        }
    }

    private var keyLinkTitle: String {
        switch provider.group {
        case .local: "Download \(provider.name) ↗"
        case .free: "Get a free API key ↗"
        default: "Get an API key ↗"
        }
    }

    private var modelChoices: [ModelInfo] {
        fetchedModels.isEmpty ? provider.suggestedModels.map { ModelInfo(id: $0) } : fetchedModels
    }

    private func binding(_ keyPath: ReferenceWritableKeyPath<Preferences, [String: String]>, default value: String) -> Binding<String> {
        let id = provider.id
        return Binding(
            get: { preferences[keyPath: keyPath][id] ?? value },
            set: { preferences[keyPath: keyPath][id] = $0 }
        )
    }

    private func abbreviate(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    private func load() {
        fetchTask?.cancel()
        fetchTask = nil
        testTask?.cancel()
        testTask = nil
        apiKey = state.apiKey(for: provider)
        savedKey = apiKey
        fetchedModels = []
        fetchError = nil
        isFetching = false
        isTesting = false
        status = nil
    }

    private func chooseCLI() {
        let panel = NSOpenPanel()
        panel.title = "Select the \(provider.executable) executable file"
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".local/bin")
        if panel.runModal() == .OK, let url = panel.url {
            preferences.cliPaths[provider.id] = url.path
        }
    }

    private func saveKey(for provider: Provider) {
        guard apiKey != savedKey else { return }
        state.setAPIKey(apiKey, for: provider)
        savedKey = apiKey
    }

    private func test() {
        testTask?.cancel()
        saveKey(for: provider)
        let backend = state.makeBackend(for: provider)
        let providerID = provider.id
        isTesting = true
        status = nil
        testTask = Task {
            let result = await backend.test()
            guard !Task.isCancelled, provider.id == providerID else { return }
            status = result
            isTesting = false
        }
    }

    private func fetchModels() {
        fetchTask?.cancel()
        saveKey(for: provider)
        let backend = state.makeBackend(for: provider)
        let providerID = provider.id
        isFetching = true
        fetchError = nil
        fetchTask = Task {
            do {
                let models = try await backend.listModels()
                guard !Task.isCancelled, provider.id == providerID else { return }
                fetchedModels = models
                if fetchedModels.isEmpty { fetchError = "The provider sent no models." }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, provider.id == providerID else { return }
                fetchError = error.localizedDescription
            }
            if provider.id == providerID { isFetching = false }
        }
    }
}

private struct Footer: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - General

private struct GeneralSettingsView: View {
    let state: AppState
    @Bindable var preferences: Preferences
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section {
                LabeledContent("Use Lexa") {
                    HotKeyRecorder(state: state)
                }
            } header: {
                Text("Shortcut")
            } footer: {
                if !state.hotKeyRegistered {
                    Label("Another app uses this shortcut. Select a different shortcut.", systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }

            Section("Text") {
                Picker("Default action", selection: $preferences.defaultActionID) {
                    ForEach(WritingAction.defaultChoices) { action in
                        Text(action.title).tag(action.id)
                    }
                    Text("Translate").tag(WritingAction.translate("").id)
                }
                Picker("Translate to", selection: $preferences.translateLanguage) {
                    ForEach(WritingAction.languages, id: \.self) { Text($0).tag($0) }
                }
                Toggle("Start the default action immediately", isOn: $preferences.autoRun)
            }

            Section {
                LabeledContent("Version") {
                    Text(AppInfo.displayVersion).textSelection(.enabled)
                }
                Toggle("Find updates automatically", isOn: $preferences.findUpdates)
                    .onChange(of: preferences.findUpdates) { _, enabled in state.updater.setAutomatic(enabled) }
                UpdateStatusRow(updater: state.updater)
            } header: {
                Text("Updates")
            } footer: {
                if let date = state.updater.lastSearch {
                    Footer("Lexa looked for updates \(date.formatted(.relative(presentation: .named))).")
                }
            }

            Section {
                Toggle("Start Lexa at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                LabeledContent("Accessibility") {
                    if state.accessibilityGranted {
                        Label("Access given", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Give Access…") { state.requestAccessibility() }
                            .buttonStyle(.borderedProminent)
                    }
                }
            } header: {
                Text("System")
            } footer: {
                Footer("With Accessibility access, Lexa can copy the selected text and paste the result. Lexa sends your text only to the provider that you select.")
            }
        }
        .settingsPage()
        .task {
            while !Task.isCancelled {
                state.refreshAccessibility()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

private struct HotKeyRecorder: View {
    let state: AppState
    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                isRecording ? stop() : start()
            } label: {
                Text(isRecording ? "Press a shortcut" : state.preferences.hotKey.display)
                    .font(.body.monospaced())
                    .frame(minWidth: 100)
            }
            .modifier(RecordingButtonStyle(isRecording: isRecording))
            .help(isRecording ? "Press a shortcut. Press Esc to cancel." : "Click to change the shortcut")
            if state.preferences.hotKey != .default, !isRecording {
                Button {
                    state.preferences.hotKey = .default
                    state.registerHotKey()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(.borderless)
                .help("Set the shortcut to \(HotKeyCombo.default.display)")
            }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        isRecording = true
        state.suspendHotKey()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stop()
            } else if let combo = HotKeyCombo(event: event) {
                state.preferences.hotKey = combo
                stop()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if isRecording {
            isRecording = false
            state.registerHotKey()
        }
    }
}

private struct RecordingButtonStyle: ViewModifier {
    let isRecording: Bool

    func body(content: Content) -> some View {
        if isRecording {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}
