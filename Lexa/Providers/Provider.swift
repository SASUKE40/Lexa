import Foundation

nonisolated enum ProviderKind: Sendable, Hashable {
    case openAICompatible
    case codexCLI
    case claudeCLI
    case geminiCLI
    /// Apple's on-device model (Foundation Models framework).
    case appleOnDevice
}

nonisolated enum ProviderGroup: String, CaseIterable, Sendable {
    case free = "Free API Providers"
    case paid = "Paid API Providers"
    case local = "Local"
    case subscription = "Subscriptions"
}

nonisolated enum SignInMethod: Sendable, Hashable {
    case openRouter
    case nousPortal
    case gitHub
    case gitHubCLI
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
    static let openRouter = Provider(
        id: "openrouter", name: "OpenRouter", kind: .openAICompatible, group: .free,
        baseURL: "https://openrouter.ai/api/v1", defaultModel: "openrouter/free",
        suggestedModels: ["openrouter/free"],
        keyURL: URL(string: "https://openrouter.ai/keys"), needsKey: true,
        note: "Many models are free. The \"openrouter/free\" model selects a free model for you.",
        extraHeaders: ["HTTP-Referer": "https://github.com/SASUKE40/Lexa", "X-Title": "Lexa"],
        signIn: [.openRouter])

    static let nous = Provider(
        id: "nous", name: "Nous Portal", kind: .openAICompatible, group: .free,
        baseURL: "https://inference-api.nousresearch.com/v1", defaultModel: "Hermes-4-70B",
        suggestedModels: ["Hermes-4-70B", "Hermes-4-405B"],
        keyURL: URL(string: "https://portal.nousresearch.com"), needsKey: true,
        note: "Sign in with your Nous Portal subscription, or use an API key.",
        signIn: [.nousPortal])

    static let groq = Provider(
        id: "groq", name: "Groq", kind: .openAICompatible, group: .free,
        baseURL: "https://api.groq.com/openai/v1", defaultModel: "llama-3.3-70b-versatile",
        suggestedModels: ["llama-3.3-70b-versatile", "llama-3.1-8b-instant", "openai/gpt-oss-120b"],
        keyURL: URL(string: "https://console.groq.com/keys"), needsKey: true,
        note: "Very fast models that are free to use, with a rate limit.")

    static let cerebras = Provider(
        id: "cerebras", name: "Cerebras", kind: .openAICompatible, group: .free,
        baseURL: "https://api.cerebras.ai/v1", defaultModel: "gpt-oss-120b",
        suggestedModels: ["gpt-oss-120b", "llama-3.3-70b", "qwen-3-32b"],
        keyURL: URL(string: "https://cloud.cerebras.ai"), needsKey: true,
        note: "Very fast models that are free to use, with a rate limit.")

    static let gemini = Provider(
        id: "gemini", name: "Google Gemini", kind: .openAICompatible, group: .free,
        baseURL: "https://generativelanguage.googleapis.com/v1beta/openai", defaultModel: "gemini-2.5-flash",
        suggestedModels: ["gemini-2.5-flash", "gemini-2.5-flash-lite", "gemini-2.5-pro"],
        keyURL: URL(string: "https://aistudio.google.com/apikey"), needsKey: true,
        note: "Free to use with an API key from Google AI Studio.")

    static let mistral = Provider(
        id: "mistral", name: "Mistral", kind: .openAICompatible, group: .free,
        baseURL: "https://api.mistral.ai/v1", defaultModel: "mistral-small-latest",
        suggestedModels: ["mistral-small-latest", "mistral-medium-latest", "open-mistral-nemo"],
        keyURL: URL(string: "https://console.mistral.ai/api-keys"), needsKey: true,
        note: "Free to use with the \"Experiment\" plan.",
        acceptsStreamUsage: false)

    static let github = Provider(
        id: "github", name: "GitHub Models", kind: .openAICompatible, group: .free,
        baseURL: "https://models.github.ai/inference", defaultModel: "openai/gpt-4.1-mini",
        suggestedModels: ["openai/gpt-4.1-mini", "openai/gpt-4.1", "meta/llama-3.3-70b-instruct"],
        keyURL: URL(string: "https://github.com/settings/personal-access-tokens"), needsKey: true,
        note: "Sign in with GitHub, or use a GitHub token that has the \"models: read\" permission.",
        signIn: [.gitHub, .gitHubCLI])

    static let nvidia = Provider(
        id: "nvidia", name: "NVIDIA NIM", kind: .openAICompatible, group: .free,
        baseURL: "https://integrate.api.nvidia.com/v1", defaultModel: "meta/llama-3.3-70b-instruct",
        suggestedModels: ["meta/llama-3.3-70b-instruct", "openai/gpt-oss-120b", "nvidia/nemotron-3-ultra-550b-a55b"],
        keyURL: URL(string: "https://build.nvidia.com"), needsKey: true,
        note: "Free with an NVIDIA Developer Program account, with a rate limit.")

    static let huggingFace = Provider(
        id: "huggingface", name: "Hugging Face", kind: .openAICompatible, group: .free,
        baseURL: "https://router.huggingface.co/v1", defaultModel: "openai/gpt-oss-120b",
        suggestedModels: ["openai/gpt-oss-120b", "meta-llama/Llama-3.3-70B-Instruct", "Qwen/Qwen3-32B"],
        keyURL: URL(string: "https://huggingface.co/settings/tokens"), needsKey: true,
        note: "Each month, you get free credits. Use a token that has the \"Make calls to Inference Providers\" permission.")

    static let zai = Provider(
        id: "zai", name: "Z.ai (GLM)", kind: .openAICompatible, group: .free,
        baseURL: "https://api.z.ai/api/paas/v4", defaultModel: "glm-4.7-flash",
        suggestedModels: ["glm-4.7-flash", "glm-4.6v-flash"],
        keyURL: URL(string: "https://z.ai/manage-apikey/apikey-list"), needsKey: true,
        note: "The GLM Flash models are free to use. For mainland China, use https://open.bigmodel.cn/api/paas/v4 as the base URL.",
        editableBaseURL: true)

    static let cohere = Provider(
        id: "cohere", name: "Cohere", kind: .openAICompatible, group: .free,
        baseURL: "https://api.cohere.ai/compatibility/v1", defaultModel: "command-a-03-2025",
        suggestedModels: ["command-a-03-2025", "command-r-plus-08-2024", "command-r7b-12-2024"],
        keyURL: URL(string: "https://dashboard.cohere.com/api-keys"), needsKey: true,
        note: "The free trial key has a monthly limit. Use it only for work that is not commercial.",
        acceptsStreamUsage: false)

    static let cloudflare = Provider(
        id: "cloudflare", name: "Cloudflare Workers AI", kind: .openAICompatible, group: .free,
        baseURL: "https://api.cloudflare.com/client/v4/accounts/ACCOUNT_ID/ai/v1",
        defaultModel: "@cf/openai/gpt-oss-120b",
        suggestedModels: ["@cf/openai/gpt-oss-120b", "@cf/meta/llama-3.3-70b-instruct-fp8-fast"],
        keyURL: URL(string: "https://dash.cloudflare.com/profile/api-tokens"), needsKey: true,
        note: "Free each day, with a limit. In the base URL, replace ACCOUNT_ID with your Cloudflare account ID.",
        editableBaseURL: true)

    static let ovh = Provider(
        id: "ovh", name: "OVHcloud AI Endpoints", kind: .openAICompatible, group: .free,
        baseURL: "https://oai.endpoints.kepler.ai.cloud.ovh.net/v1", defaultModel: "gpt-oss-120b",
        suggestedModels: ["gpt-oss-120b", "Meta-Llama-3_3-70B-Instruct"],
        keyURL: URL(string: "https://www.ovhcloud.com/en/public-cloud/ai-endpoints/catalog/"), keyIsOptional: true,
        note: "Free to use without a key, with a low rate limit. The servers are in the EU.")

    static let openAI = Provider(
        id: "openai", name: "OpenAI", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.openai.com/v1", defaultModel: "gpt-6-luna",
        suggestedModels: ["gpt-6-luna", "gpt-6.2-sol", "gpt-6.2-astra", "gpt-5.4-mini"],
        keyURL: URL(string: "https://platform.openai.com/api-keys"), needsKey: true,
        note: "Uses your OpenAI API account. You pay for each request.")

    static let anthropic = Provider(
        id: "anthropic", name: "Anthropic", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.anthropic.com/v1", defaultModel: "claude-haiku-5-5",
        suggestedModels: ["claude-haiku-5-5", "claude-sonnet-5-5", "claude-opus-5-5", "claude-fable-5-2"],
        keyURL: URL(string: "https://platform.claude.com/settings/keys"), needsKey: true,
        note: "Uses your Claude API account. You pay for each request.",
        extraHeaders: ["anthropic-version": "2023-06-01"], keyHeader: "x-api-key")

    static let xAI = Provider(
        id: "xai", name: "xAI (Grok)", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.x.ai/v1", defaultModel: "grok-4-1-fast-non-reasoning",
        suggestedModels: ["grok-4-1-fast-non-reasoning", "grok-4-1-fast-reasoning"],
        keyURL: URL(string: "https://console.x.ai"), needsKey: true,
        note: "Uses your xAI API account. You pay for each request.")

    static let deepSeek = Provider(
        id: "deepseek", name: "DeepSeek", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.deepseek.com/v1", defaultModel: "deepseek-chat",
        suggestedModels: ["deepseek-chat", "deepseek-reasoner"],
        keyURL: URL(string: "https://platform.deepseek.com/api_keys"), needsKey: true,
        note: "Low-cost models. You pay for each request.")

    static let moonshot = Provider(
        id: "moonshot", name: "Moonshot AI (Kimi)", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.moonshot.ai/v1", defaultModel: "kimi-k3.1-pro",
        suggestedModels: ["kimi-k3.1-pro", "kimi-k3.1-pro-highspeed", "kimi-k3"],
        keyURL: URL(string: "https://platform.moonshot.ai/console/api-keys"), needsKey: true,
        note: "For mainland China, use https://api.moonshot.cn/v1 as the base URL.",
        editableBaseURL: true)

    static let qwen = Provider(
        id: "qwen", name: "Alibaba Cloud (Qwen)", kind: .openAICompatible, group: .paid,
        baseURL: "https://dashscope-intl.aliyuncs.com/compatible-mode/v1", defaultModel: "qwen-flash",
        suggestedModels: ["qwen-flash", "qwen-plus", "qwen-max"],
        keyURL: URL(string: "https://modelstudio.console.alibabacloud.com"), needsKey: true,
        note: "Each API key operates only in its region. If necessary, change the base URL to the URL of your region.",
        editableBaseURL: true)

    static let miniMax = Provider(
        id: "minimax", name: "MiniMax", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.minimax.io/v1", defaultModel: "MiniMax-M3.1-Flash",
        suggestedModels: ["MiniMax-M3.1-Flash", "MiniMax-M3", "MiniMax-M2.7"],
        keyURL: URL(string: "https://platform.minimax.io"), needsKey: true,
        note: "For mainland China, use https://api.minimaxi.com/v1 as the base URL.",
        editableBaseURL: true)

    static let perplexity = Provider(
        id: "perplexity", name: "Perplexity", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.perplexity.ai", defaultModel: "sonar",
        suggestedModels: ["sonar", "sonar-pro"],
        keyURL: URL(string: "https://www.perplexity.ai/account/api/keys"), needsKey: true,
        note: "Uses your Perplexity API account. You pay for each request.")

    static let together = Provider(
        id: "together", name: "Together AI", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.together.xyz/v1", defaultModel: "meta-llama/Llama-3.3-70B-Instruct-Turbo",
        suggestedModels: ["meta-llama/Llama-3.3-70B-Instruct-Turbo", "openai/gpt-oss-120b", "deepseek-ai/DeepSeek-V3"],
        keyURL: URL(string: "https://api.together.ai/settings/api-keys"), needsKey: true,
        note: "Many open models. You pay for each request.")

    static let fireworks = Provider(
        id: "fireworks", name: "Fireworks AI", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.fireworks.ai/inference/v1", defaultModel: "accounts/fireworks/models/gpt-oss-120b",
        suggestedModels: ["accounts/fireworks/models/gpt-oss-120b", "accounts/fireworks/models/llama-v3p3-70b-instruct"],
        keyURL: URL(string: "https://app.fireworks.ai/settings/users/api-keys"), needsKey: true,
        note: "Fast open models. You pay for each request.")

    static let deepInfra = Provider(
        id: "deepinfra", name: "DeepInfra", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.deepinfra.com/v1/openai", defaultModel: "meta-llama/Llama-3.3-70B-Instruct-Turbo",
        suggestedModels: ["meta-llama/Llama-3.3-70B-Instruct-Turbo", "openai/gpt-oss-120b"],
        keyURL: URL(string: "https://deepinfra.com/dash/api_keys"), needsKey: true,
        note: "Low-cost open models. You pay for each request.")

    static let novita = Provider(
        id: "novita", name: "Novita AI", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.novita.ai/openai", defaultModel: "openai/gpt-oss-120b",
        suggestedModels: ["openai/gpt-oss-120b", "meta-llama/llama-3.3-70b-instruct"],
        keyURL: URL(string: "https://novita.ai/settings/key-management"), needsKey: true,
        note: "Low-cost open models. You pay for each request.")

    static let hyperbolic = Provider(
        id: "hyperbolic", name: "Hyperbolic", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.hyperbolic.xyz/v1", defaultModel: "meta-llama/Llama-3.3-70B-Instruct",
        suggestedModels: ["meta-llama/Llama-3.3-70B-Instruct", "openai/gpt-oss-120b"],
        keyURL: URL(string: "https://app.hyperbolic.ai/settings"), needsKey: true,
        note: "Low-cost open models. You pay for each request.")

    static let nebius = Provider(
        id: "nebius", name: "Nebius Token Factory", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.tokenfactory.nebius.com/v1", defaultModel: "openai/gpt-oss-120b",
        suggestedModels: ["openai/gpt-oss-120b", "moonshotai/Kimi-K2.5", "meta-llama/Llama-3.3-70B-Instruct"],
        keyURL: URL(string: "https://tokenfactory.nebius.com"), needsKey: true,
        note: "Open models on servers in the EU and the US. You pay for each request.")

    static let sambaNova = Provider(
        id: "sambanova", name: "SambaNova", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.sambanova.ai/v1", defaultModel: "Meta-Llama-3.3-70B-Instruct",
        suggestedModels: ["Meta-Llama-3.3-70B-Instruct", "gpt-oss-120b", "DeepSeek-V3.1"],
        keyURL: URL(string: "https://cloud.sambanova.ai/apis"), needsKey: true,
        note: "Very fast open models. New accounts get free credits.")

    static let scaleway = Provider(
        id: "scaleway", name: "Scaleway", kind: .openAICompatible, group: .paid,
        baseURL: "https://api.scaleway.ai/v1", defaultModel: "gpt-oss-120b",
        suggestedModels: ["gpt-oss-120b", "llama-3.3-70b-instruct", "mistral-small-3.2-24b-instruct-2506"],
        keyURL: URL(string: "https://console.scaleway.com/iam/api-keys"), needsKey: true,
        note: "Open models on servers in the EU. You pay for each request.")

    static let vercel = Provider(
        id: "vercel", name: "Vercel AI Gateway", kind: .openAICompatible, group: .paid,
        baseURL: "https://ai-gateway.vercel.sh/v1", defaultModel: "openai/gpt-oss-120b",
        suggestedModels: ["openai/gpt-oss-120b", "anthropic/claude-haiku-5-5", "google/gemini-2.5-flash"],
        keyURL: URL(string: "https://vercel.com/ai-gateway"), needsKey: true,
        note: "One key for models from many providers. You pay for each request.")

    static let azure = Provider(
        id: "azure", name: "Azure OpenAI", kind: .openAICompatible, group: .paid,
        baseURL: "https://RESOURCE.openai.azure.com/openai/v1",
        keyURL: URL(string: "https://ai.azure.com"), needsKey: true,
        note: "In the base URL, replace RESOURCE with the name of your Azure resource. Use your deployment name as the model.",
        keyHeader: "api-key", editableBaseURL: true)

    static let ollama = Provider(
        id: "ollama", name: "Ollama", kind: .openAICompatible, group: .local,
        baseURL: "http://localhost:11434/v1", defaultModel: "llama3.2",
        suggestedModels: ["llama3.2", "qwen3", "gemma3"],
        keyURL: URL(string: "https://ollama.com/download"),
        note: "The model operates on your Mac. Your text stays on your Mac.")

    static let lmStudio = Provider(
        id: "lmstudio", name: "LM Studio", kind: .openAICompatible, group: .local,
        baseURL: "http://localhost:1234/v1",
        keyURL: URL(string: "https://lmstudio.ai"),
        note: "Start the local server in LM Studio. Then download the model list.")

    static let llamaCpp = Provider(
        id: "llamacpp", name: "llama.cpp", kind: .openAICompatible, group: .local,
        baseURL: "http://localhost:8080/v1",
        keyURL: URL(string: "https://github.com/ggml-org/llama.cpp"),
        note: "Start llama-server with a model. The model operates on your Mac. Your text stays on your Mac.")

    static let jan = Provider(
        id: "jan", name: "Jan", kind: .openAICompatible, group: .local,
        baseURL: "http://localhost:1337/v1",
        keyURL: URL(string: "https://jan.ai"), keyIsOptional: true,
        note: "Start the local API server in Jan. If you set an API key in Jan, paste it here.")

    static let vllm = Provider(
        id: "vllm", name: "vLLM", kind: .openAICompatible, group: .local,
        baseURL: "http://localhost:8000/v1",
        keyURL: URL(string: "https://docs.vllm.ai"), keyIsOptional: true,
        note: "Start vllm serve with a model. Then download the model list.")

    static let localAI = Provider(
        id: "localai", name: "LocalAI", kind: .openAICompatible, group: .local,
        baseURL: "http://localhost:8080/v1",
        keyURL: URL(string: "https://localai.io"), keyIsOptional: true,
        note: "Start LocalAI. Then download the model list. Your text stays on your Mac.")

    static let koboldCpp = Provider(
        id: "koboldcpp", name: "KoboldCpp", kind: .openAICompatible, group: .local,
        baseURL: "http://localhost:5001/v1",
        keyURL: URL(string: "https://github.com/LostRuins/koboldcpp"),
        note: "Start KoboldCpp with a model. Your text stays on your Mac.")

    static let appleOnDevice = Provider(
        id: "apple", name: "Apple Intelligence (on device)", kind: .appleOnDevice, group: .local,
        defaultModel: "default",
        note: "Uses the Apple Intelligence model on this Mac. It is free, and your text stays on your Mac. It is best for short text.")

    static let custom = Provider(
        id: "custom", name: "Custom (OpenAI-compatible)", kind: .openAICompatible, group: .local,
        keyIsOptional: true,
        note: "Use a server that has an OpenAI-compatible /chat/completions endpoint.",
        acceptsStreamUsage: false)

    static let codex = Provider(
        id: "codex", name: "ChatGPT (Codex CLI)", kind: .codexCLI, group: .subscription,
        defaultModel: CodexModels.available().first ?? "", suggestedModels: CodexModels.available(),
        keyURL: URL(string: "https://developers.openai.com/codex/cli"),
        note: "Uses your ChatGPT plan through the codex CLI. It is slower than an API provider.",
        executable: "codex")

    static let claude = Provider(
        id: "claude", name: "Claude (Claude Code CLI)", kind: .claudeCLI, group: .subscription,
        defaultModel: "opus", suggestedModels: ["opus", "fable", "sonnet", "haiku"],
        keyURL: URL(string: "https://claude.com/product/claude-code"),
        note: "Uses your Claude plan through the claude CLI. It is slower than an API provider.",
        executable: "claude")

    static let geminiCLI = Provider(
        id: "gemini-cli", name: "Google Gemini (Gemini CLI)", kind: .geminiCLI, group: .subscription,
        defaultModel: "flash", suggestedModels: ["flash", "pro", "flash-lite", "auto"],
        keyURL: URL(string: "https://geminicli.com"),
        note: "Uses your Google account or Gemini plan through the gemini CLI. It is slower than an API provider.",
        executable: "gemini")

    static let all: [Provider] = [
        openRouter, nous, groq, cerebras, gemini, mistral, github, nvidia, huggingFace, zai, cohere, cloudflare, ovh,
        openAI, anthropic, xAI, deepSeek, moonshot, qwen, miniMax, perplexity, together, fireworks, deepInfra,
        novita, hyperbolic, nebius, sambaNova, scaleway, vercel, azure,
        ollama, lmStudio, llamaCpp, jan, vllm, localAI, koboldCpp, appleOnDevice, custom,
        codex, claude, geminiCLI,
    ]

    static func with(id: String) -> Provider {
        all.first { $0.id == id } ?? openRouter
    }
}
