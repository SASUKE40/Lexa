import Foundation

nonisolated enum ProviderKind: String, Sendable, Hashable, Decodable {
    case openAICompatible = "openai-compatible"
    case codexCLI = "codex-cli"
    case claudeCLI = "claude-cli"
    case geminiCLI = "gemini-cli"
    /// Apple's on-device model (Foundation Models framework).
    case appleOnDevice = "apple-on-device"
}

nonisolated enum ProviderGroup: String, CaseIterable, Sendable, Decodable {
    case free
    case paid
    case local
    case subscription

    var title: String {
        switch self {
        case .free: "Free API Providers"
        case .paid: "Paid API Providers"
        case .local: "Local"
        case .subscription: "Subscriptions"
        }
    }
}

nonisolated enum SignInMethod: String, Sendable, Hashable, Decodable {
    case openRouter = "openrouter"
    case nousPortal = "nous-portal"
    case gitHub = "github"
    case gitHubCLI = "github-cli"
}

nonisolated struct Provider: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let kind: ProviderKind
    let group: ProviderGroup
    var baseURL = ""
    var defaultModel = ""
    var suggestedModels: [String] = []
    var keyURL: URL?
    var needsKey = false
    /// Shows the API key field, but the provider also operates without a key.
    var keyIsOptional = false
    var note = ""
    var extraHeaders: [String: String] = [:]
    /// Sends the API key in this header (for example `x-api-key`) instead of `Authorization: Bearer`.
    var keyHeader: String?
    /// Lets the user edit the base URL of a cloud provider (account IDs, resource names, regions).
    var editableBaseURL = false
    /// Whether `/chat/completions` accepts `stream_options: {"include_usage": true}` without rejecting it.
    var acceptsStreamUsage = true
    /// Name of the CLI binary for subscription providers.
    var executable = ""
    /// Ways to sign in instead of pasting an API key.
    var signIn: [SignInMethod] = []

    var isCLI: Bool { kind == .codexCLI || kind == .claudeCLI || kind == .geminiCLI }
    var allowsBaseURLEdit: Bool { kind == .openAICompatible && (group == .local || editableBaseURL) }
    var showsKeyField: Bool { needsKey || keyIsOptional }
    var supportsStreamUsageOption: Bool { kind == .openAICompatible && acceptsStreamUsage }
    /// The model list comes from the provider (`/models`), not only from `suggestedModels`.
    var canDownloadModels: Bool { kind == .openAICompatible }
}

nonisolated extension Provider {
    /// All providers, in the order of `catalog/providers.json`. The Windows and Linux app reads the same file.
    static let all: [Provider] = ProviderCatalog.load()

    static func catalogEntry(_ id: String) -> Provider {
        guard let provider = all.first(where: { $0.id == id }) else {
            fatalError("providers.json has no provider with the ID \"\(id)\".")
        }
        return provider
    }

    static let openRouter = catalogEntry("openrouter")
    static let nous = catalogEntry("nous")
    static let groq = catalogEntry("groq")
    static let cerebras = catalogEntry("cerebras")
    static let gemini = catalogEntry("gemini")
    static let mistral = catalogEntry("mistral")
    static let github = catalogEntry("github")
    static let nvidia = catalogEntry("nvidia")
    static let huggingFace = catalogEntry("huggingface")
    static let zai = catalogEntry("zai")
    static let cohere = catalogEntry("cohere")
    static let cloudflare = catalogEntry("cloudflare")
    static let ovh = catalogEntry("ovh")
    static let openAI = catalogEntry("openai")
    static let anthropic = catalogEntry("anthropic")
    static let xAI = catalogEntry("xai")
    static let deepSeek = catalogEntry("deepseek")
    static let moonshot = catalogEntry("moonshot")
    static let qwen = catalogEntry("qwen")
    static let miniMax = catalogEntry("minimax")
    static let perplexity = catalogEntry("perplexity")
    static let together = catalogEntry("together")
    static let fireworks = catalogEntry("fireworks")
    static let deepInfra = catalogEntry("deepinfra")
    static let novita = catalogEntry("novita")
    static let hyperbolic = catalogEntry("hyperbolic")
    static let nebius = catalogEntry("nebius")
    static let sambaNova = catalogEntry("sambanova")
    static let scaleway = catalogEntry("scaleway")
    static let vercel = catalogEntry("vercel")
    static let azure = catalogEntry("azure")
    static let ollama = catalogEntry("ollama")
    static let lmStudio = catalogEntry("lmstudio")
    static let llamaCpp = catalogEntry("llamacpp")
    static let jan = catalogEntry("jan")
    static let vllm = catalogEntry("vllm")
    static let localAI = catalogEntry("localai")
    static let koboldCpp = catalogEntry("koboldcpp")
    static let appleOnDevice = catalogEntry("apple")
    static let custom = catalogEntry("custom")
    static let codex = catalogEntry("codex")
    static let claude = catalogEntry("claude")
    static let geminiCLI = catalogEntry("gemini-cli")

    static func with(id: String) -> Provider {
        all.first { $0.id == id } ?? openRouter
    }
}
