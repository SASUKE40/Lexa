import AppKit
import SwiftUI

/// The window that Lexa shows at the first launch: Accessibility, a provider, and a try with sample text.
final class SetupWindowController {
    private let state: AppState
    private var window: NSWindow?

    init(state: AppState) {
        self.state = state
    }

    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: SetupView(state: state, close: { [weak self] in self?.close() }))
            hosting.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: TopAnchoredController(child: hosting))
            window.title = "Set Up Lexa"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        // macOS can refuse the activation (for example, when a Login Item starts Lexa). The first window
        // of a new user must not open behind other apps.
        window?.orderFrontRegardless()
    }

    func close() {
        window?.close()
    }
}

/// Resizes the window from its top edge when the content height changes (for example, after a sign-in).
/// The default resize keeps the bottom edge, and then a taller window can go below the screen.
private final class TopAnchoredController: NSViewController {
    private let child: NSViewController

    init(child: NSViewController) {
        self.child = child
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    override func loadView() {
        addChild(child)
        view = NSView()
        child.view.translatesAutoresizingMaskIntoConstraints = true
        child.view.autoresizingMask = [.width, .height]
        view.addSubview(child.view)
        let size = child.preferredContentSize
        view.frame.size = size
        child.view.frame = view.bounds
        preferredContentSize = size
    }

    override func preferredContentSizeDidChange(for viewController: NSViewController) {
        super.preferredContentSizeDidChange(for: viewController)
        let size = viewController.preferredContentSize
        guard size.width > 0, size.height > 0 else { return }
        guard let window = view.window else {
            view.frame.size = size
            return
        }
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        if let visible = window.screen?.visibleFrame, frame.minY < visible.minY {
            frame.origin.y = min(visible.minY, visible.maxY - frame.height)
        }
        window.setFrame(frame, display: true, animate: window.isVisible)
    }
}

struct SetupView: View {
    let state: AppState
    let close: () -> Void

    static let sampleText = "Their going to the libary tomorow, and they wants me to come to."

    @State private var accessibilityGranted = Accessibility.isTrusted
    @State private var providerReady = false
    @State private var openRouterKey = ""
    @State private var sample = SetupView.sampleText
    @State private var sampleReplaced = false

    private var preferences: Preferences { state.preferences }
    private var provider: Provider { preferences.provider }
    private var hotKey: String { preferences.hotKey.display }

    private var isReady: Bool { accessibilityGranted && providerReady }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                accessibilitySection
                providerSection
                trySection
            }
            .formStyle(.grouped)
            .scrollDisabled(true)

            HStack {
                Text("To change the settings later, click the menu bar icon.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                if isReady {
                    Button("Done", action: close).buttonStyle(.borderedProminent)
                } else {
                    Button("Done", action: close)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .task {
            // System Settings gives the access, and the Settings window can add a key. Neither tells this view.
            while !Task.isCancelled {
                refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onChange(of: preferences.providerID) { refresh() }
    }

    // MARK: - Steps

    private var accessibilitySection: some View {
        Section {
            if accessibilityGranted {
                Label("Access given", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                LabeledContent("Accessibility") {
                    Button("Open System Settings") { state.requestAccessibility() }
                        .buttonStyle(.borderedProminent)
                }
            }
        } header: {
            StepHeader(number: 1, title: "Give Accessibility access", done: accessibilityGranted)
        } footer: {
            if !accessibilityGranted {
                Footnote("Lexa must have this access to copy the selected text and paste the result. In System Settings, turn on Lexa.")
            }
        }
    }

    private var providerSection: some View {
        Section {
            LabeledContent("Provider") {
                HStack(spacing: 6) {
                    ModelLogo(provider: provider, size: 16)
                    Text(provider.name)
                    if providerReady {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                }
            }
            if !providerReady {
                if provider.kind == .appleOnDevice, let problem = appleProblem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if AppleOnDeviceBackend.isAvailable, provider.kind != .appleOnDevice {
                    LabeledContent("On this Mac") {
                        Button("Use Apple Intelligence") { preferences.providerID = Provider.appleOnDevice.id }
                            .buttonStyle(.borderedProminent)
                    }
                }
                ProviderSignInView(state: state, provider: .openRouter, apiKey: $openRouterKey) {
                    preferences.providerID = Provider.openRouter.id
                    refresh()
                }
            }
            LabeledContent(providerReady ? "Other providers" : "Or") {
                Button(providerReady ? "Select a Different Provider…" : "Use a Different Provider…") {
                    state.showSettings(tab: .provider)
                }
            }
        } header: {
            StepHeader(number: 2, title: "Connect a provider", done: providerReady)
        } footer: {
            Footnote(providerFootnote)
        }
    }

    private var trySection: some View {
        Section {
            TextField("Sample text", text: $sample, axis: .vertical)
                .labelsHidden()
                .lineLimit(2...4)
                .onChange(of: sample) { _, new in if new == Self.sampleText { sampleReplaced = false } }
            HStack {
                Button("Try Lexa on This Text") {
                    state.trySample(sample) { result in
                        sample = result
                        sampleReplaced = true
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(sample.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if sample != Self.sampleText {
                    Button("Reset the Text") {
                        sample = Self.sampleText
                        sampleReplaced = false
                    }
                }
            }
        } header: {
            StepHeader(number: 3, title: "Try Lexa", done: sampleReplaced)
        } footer: {
            Footnote(sampleReplaced
                ? "Lexa is ready. Select text in an app. Then press \(hotKey)."
                : "In the popup window, look at the changes. Then press ↩ to replace the text.")
        }
    }

    // MARK: - State

    private var appleProblem: String? {
        #if canImport(FoundationModels)
        AppleOnDeviceBackend.availabilityProblem()
        #else
        AppleOnDeviceBackend.unavailableMessage
        #endif
    }

    private var providerFootnote: String {
        if provider.kind == .appleOnDevice, providerReady {
            return "The Apple Intelligence model operates on this Mac. Your text stays on this Mac."
        }
        if providerReady {
            return "Lexa sends your text only to \(provider.name)."
        }
        return "OpenRouter has free models. Sign in with your browser. Lexa then saves an OpenRouter API key."
    }

    private func refresh() {
        let granted = Accessibility.isTrusted
        if granted != accessibilityGranted { accessibilityGranted = granted }
        state.refreshAccessibility()
        let ready = state.providerIsReady
        if ready != providerReady { providerReady = ready }
    }
}

private struct StepHeader: View {
    let number: Int
    let title: String
    let done: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle")
                .foregroundStyle(done ? .green : .secondary)
            Text(title)
        }
    }
}

private struct Footnote: View {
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
