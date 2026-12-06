import SwiftUI

/// Identifies the model or provider brand so Lexa can show a consistent vector logo everywhere.
nonisolated enum ModelBrand: String, CaseIterable, Hashable, Sendable {
    case google
    case openAI
    case anthropic
    case meta
    case mistral
    case deepSeek
    case qwen
    case xAI
    case nous
    case nvidia
    case groq
    case cerebras
    case openRouter
    case gitHub
    case ollama
    case lmStudio
    case cohere
    case microsoft
    case perplexity
    case baidu
    case xiaomi
    case moonshot
    case zhipu
    case miniMax
    case liquid
    case stepFun
    case apple
    case generic

    /// Detects the brand from a model ID (vendor prefix first, then model family, then provider fallback).
    static func detect(modelID: String, providerID: String? = nil) -> ModelBrand {
        let lower = modelID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // 1. Explicit vendor prefix (e.g. "google/gemma-4-31b-it:free", "openai/gpt-oss-120b").
        if let slash = lower.firstIndex(of: "/") {
            let vendor = String(lower[..<slash])
            if let brand = brandFromVendor(vendor) { return brand }
        }

        // 2. Model family name (after any "/").
        let short = lower.split(separator: "/").last.map(String.init) ?? lower
        if let brand = brandFromModelName(short) { return brand }

        // 3. Provider fallback (e.g. empty default model on Claude/Codex or custom local model).
        if let providerID { return forProvider(providerID) }
        return .generic
    }

    static func forProvider(_ providerID: String) -> ModelBrand {
        switch providerID {
        case Provider.openRouter.id: .openRouter
        case Provider.nous.id: .nous
        case Provider.groq.id: .groq
        case Provider.cerebras.id: .cerebras
        case Provider.gemini.id: .google
        case Provider.mistral.id: .mistral
        case Provider.github.id: .gitHub
        case Provider.ollama.id: .ollama
        case Provider.lmStudio.id: .lmStudio
        case Provider.codex.id: .openAI
        case Provider.claude.id: .anthropic
        case Provider.geminiCLI.id: .google
        case Provider.openAI.id: .openAI
        case Provider.anthropic.id: .anthropic
        case Provider.xAI.id: .xAI
        case Provider.deepSeek.id: .deepSeek
        case Provider.moonshot.id: .moonshot
        case Provider.qwen.id: .qwen
        case Provider.miniMax.id: .miniMax
        case Provider.perplexity.id: .perplexity
        case Provider.zai.id: .zhipu
        case Provider.cohere.id: .cohere
        case Provider.nvidia.id: .nvidia
        case Provider.azure.id: .microsoft
        case Provider.appleOnDevice.id: .apple
        default: .generic
        }
    }

    private static func brandFromVendor(_ vendor: String) -> ModelBrand? {
        switch vendor {
        case "google", "deepmind": .google
        case "openai": .openAI
        case "anthropic": .anthropic
        case "meta", "meta-llama": .meta
        case "mistralai", "mistral": .mistral
        case "deepseek": .deepSeek
        case "qwen", "alibaba": .qwen
        case "x-ai", "xai": .xAI
        case "nousresearch", "nous": .nous
        case "nvidia": .nvidia
        case "openrouter": .openRouter
        case "cohere": .cohere
        case "microsoft": .microsoft
        case "perplexity": .perplexity
        case "baidu": .baidu
        case "xiaomi": .xiaomi
        case "moonshotai", "moonshot": .moonshot
        case "z-ai", "zhipu", "thudm": .zhipu
        case "minimax": .miniMax
        case "liquid": .liquid
        case "stepfun": .stepFun
        default: nil
        }
    }

    private static func brandFromModelName(_ name: String) -> ModelBrand? {
        if name.hasPrefix("gemini") || name.hasPrefix("gemma") || name.hasPrefix("imagen")
            || name.hasPrefix("veo") || name.hasPrefix("lyria") || name.hasPrefix("palm")
            || name.hasPrefix("deep-research") || name.hasPrefix("nano-banana") || name.hasPrefix("learnlm") {
            return .google
        }
        if name.hasPrefix("gpt") || name.hasPrefix("chatgpt") || name.hasPrefix("codex")
            || name.hasPrefix("o1") || name.hasPrefix("o3") || name.hasPrefix("o4")
            || name.hasPrefix("dall-e") || name.hasPrefix("whisper") {
            return .openAI
        }
        if name.hasPrefix("claude") || name == "opus" || name == "sonnet" || name == "haiku" || name == "fable" {
            return .anthropic
        }
        if name.hasPrefix("llama") || name.contains("llama-") || name.contains("llama3") || name.contains("llama4") {
            return .meta
        }
        if name.hasPrefix("mistral") || name.hasPrefix("mixtral") || name.hasPrefix("codestral")
            || name.hasPrefix("pixtral") || name.hasPrefix("ministral") || name.hasPrefix("devstral")
            || name.hasPrefix("magistral") || name.hasPrefix("open-mistral") || name.hasPrefix("open-mixtral") {
            return .mistral
        }
        if name.hasPrefix("deepseek") { return .deepSeek }
        if name.hasPrefix("qwen") || name.hasPrefix("qwq") { return .qwen }
        if name.hasPrefix("grok") { return .xAI }
        if name.hasPrefix("hermes") || name.hasPrefix("nous") { return .nous }
        if name.hasPrefix("nemotron") { return .nvidia }
        if name.hasPrefix("command") || name.hasPrefix("aya") { return .cohere }
        if name.hasPrefix("phi-") || name.hasPrefix("phi3") || name.hasPrefix("phi4") || name.hasPrefix("mai-") {
            return .microsoft
        }
        if name.hasPrefix("sonar") { return .perplexity }
        if name.hasPrefix("ernie") { return .baidu }
        if name.hasPrefix("mimo") { return .xiaomi }
        if name.hasPrefix("kimi") || name.hasPrefix("moonshot") { return .moonshot }
        if name.hasPrefix("glm") || name.hasPrefix("chatglm") { return .zhipu }
        if name.hasPrefix("minimax") || name.hasPrefix("abab") { return .miniMax }
        if name.hasPrefix("lfm") || name.hasPrefix("liquid") { return .liquid }
        if name.hasPrefix("step-") || name.hasPrefix("stepfun") { return .stepFun }
        return nil
    }
}

/// A crisp vector brand badge for any model or provider.
struct ModelLogo: View {
    let brand: ModelBrand
    let size: CGFloat

    init(modelID: String, providerID: String? = nil, size: CGFloat = 16) {
        self.brand = ModelBrand.detect(modelID: modelID, providerID: providerID)
        self.size = size
    }

    init(provider: Provider, size: CGFloat = 16) {
        self.brand = ModelBrand.forProvider(provider.id)
        self.size = size
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(accentColor.opacity(0.14))
            glyph
                .frame(width: size * 0.64, height: size * 0.64)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var accentColor: Color {
        switch brand {
        case .google: Color(red: 0.29, green: 0.52, blue: 0.96)
        case .openAI: Color(red: 0.06, green: 0.64, blue: 0.50)
        case .anthropic: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .meta: Color(red: 0.03, green: 0.41, blue: 0.88)
        case .mistral: Color(red: 0.98, green: 0.38, blue: 0.10)
        case .deepSeek: Color(red: 0.30, green: 0.42, blue: 1.0)
        case .qwen: Color(red: 0.42, green: 0.36, blue: 0.93)
        case .xAI: .primary
        case .nous: Color(red: 0.82, green: 0.61, blue: 0.20)
        case .nvidia: Color(red: 0.46, green: 0.73, blue: 0.0)
        case .groq: Color(red: 0.96, green: 0.31, blue: 0.21)
        case .cerebras: Color(red: 0.50, green: 0.38, blue: 1.0)
        case .openRouter: Color(red: 0.39, green: 0.40, blue: 0.95)
        case .gitHub: Color(red: 0.55, green: 0.36, blue: 0.96)
        case .ollama: .primary
        case .lmStudio: Color(red: 0.49, green: 0.23, blue: 0.93)
        case .cohere: Color(red: 0.24, green: 0.58, blue: 0.50)
        case .microsoft: Color(red: 0.0, green: 0.64, blue: 0.94)
        case .perplexity: Color(red: 0.13, green: 0.52, blue: 0.56)
        case .baidu: Color(red: 0.18, green: 0.24, blue: 0.90)
        case .xiaomi: Color(red: 1.0, green: 0.41, blue: 0.0)
        case .moonshot: Color(red: 0.22, green: 0.68, blue: 0.96)
        case .zhipu: Color(red: 0.23, green: 0.51, blue: 0.96)
        case .miniMax: Color(red: 0.95, green: 0.25, blue: 0.37)
        case .liquid: Color(red: 0.04, green: 0.68, blue: 0.82)
        case .stepFun: Color(red: 0.15, green: 0.42, blue: 0.92)
        case .apple: .primary
        case .generic: .secondary
        }
    }

    @ViewBuilder
    private var glyph: some View {
        switch brand.glyph {
        case .fill(let draw) where brand == .google:
            BrandShape(draw: draw)
                .fill(LinearGradient(
                    colors: [Color(red: 0.26, green: 0.52, blue: 0.96), Color(red: 0.61, green: 0.45, blue: 0.80)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
        case .fill(let draw):
            BrandShape(draw: draw)
                .fill(accentColor)
        case .stroke(let draw, let width, let minimum):
            BrandShape(draw: draw)
                .stroke(accentColor, style: StrokeStyle(lineWidth: max(size * width, minimum), lineCap: .round, lineJoin: .round))
        case .symbol(let name):
            Image(systemName: name)
                .resizable()
                .scaledToFit()
                .foregroundStyle(accentColor)
        }
    }
}

// MARK: - Vector Brand Marks

/// How a badge draws its brand mark: a vector path in the glyph rect, or an SF Symbol.
nonisolated enum BrandGlyph {
    case fill(@Sendable (CGRect) -> Path)
    /// The line width is `width` times the badge size, but at least `minimum` points.
    case stroke(@Sendable (CGRect) -> Path, width: CGFloat, minimum: CGFloat)
    case symbol(String)
}

nonisolated private struct BrandShape: Shape {
    let draw: @Sendable (CGRect) -> Path

    func path(in rect: CGRect) -> Path { draw(rect) }
}

nonisolated private extension CGRect {
    /// The point at fractions `x` and `y` of the width and height.
    func unit(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: minX + width * x, y: minY + height * y)
    }

    /// The rect at fractions of the width and height.
    func unit(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: minX + width * x, y: minY + height * y, width: width * w, height: height * h)
    }
}

nonisolated private extension Path {
    /// Straight lines through `points` (fractions of `rect`).
    mutating func addPolyline(_ points: [(CGFloat, CGFloat)], in rect: CGRect, closed: Bool = false) {
        move(to: rect.unit(points[0].0, points[0].1))
        for (x, y) in points.dropFirst() { addLine(to: rect.unit(x, y)) }
        if closed { closeSubpath() }
    }

    mutating func addCircle(at center: CGPoint, radius r: CGFloat) {
        addEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
    }
}

nonisolated extension ModelBrand {
    var glyph: BrandGlyph {
        switch self {
        case .google:
            .fill { rect in
                let cx = rect.midX, cy = rect.midY
                var p = Path()
                p.move(to: CGPoint(x: cx, y: rect.minY))
                p.addQuadCurve(to: CGPoint(x: rect.maxX, y: cy), control: CGPoint(x: cx, y: cy))
                p.addQuadCurve(to: CGPoint(x: cx, y: rect.maxY), control: CGPoint(x: cx, y: cy))
                p.addQuadCurve(to: CGPoint(x: rect.minX, y: cy), control: CGPoint(x: cx, y: cy))
                p.addQuadCurve(to: CGPoint(x: cx, y: rect.minY), control: CGPoint(x: cx, y: cy))
                p.closeSubpath()
                return p
            }
        case .openAI:
            .stroke({ rect in
                let cx = rect.midX, cy = rect.midY
                let r = min(rect.width, rect.height) * 0.28
                let offset = min(rect.width, rect.height) * 0.21
                var p = Path()
                for i in 0..<6 {
                    let angle = Double(i) * (.pi / 3.0)
                    let x = cx + CGFloat(cos(angle)) * offset
                    let y = cy + CGFloat(sin(angle)) * offset
                    p.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                }
                return p
            }, width: 0.085, minimum: 1.1)
        case .anthropic:
            .fill { rect in
                var p = Path()
                // Left A-leg + crossbar, then the parallel diagonal slash.
                p.addPolyline([(0.06, 0.92), (0.34, 0.08), (0.49, 0.08), (0.72, 0.92),
                               (0.56, 0.92), (0.50, 0.70), (0.27, 0.70), (0.21, 0.92)], in: rect, closed: true)
                p.addPolyline([(0.62, 0.08), (0.77, 0.08), (0.97, 0.92), (0.82, 0.92)], in: rect, closed: true)
                return p
            }
        case .meta:
            .stroke({ rect in
                var p = Path()
                p.move(to: rect.unit(0.50, 0.50))
                p.addCurve(to: rect.unit(0.08, 0.55), control1: rect.unit(0.36, 0.15), control2: rect.unit(0.08, 0.15))
                p.addCurve(to: rect.unit(0.50, 0.50), control1: rect.unit(0.08, 0.90), control2: rect.unit(0.36, 0.82))
                p.addCurve(to: rect.unit(0.92, 0.55), control1: rect.unit(0.64, 0.15), control2: rect.unit(0.92, 0.15))
                p.addCurve(to: rect.unit(0.50, 0.50), control1: rect.unit(0.92, 0.90), control2: rect.unit(0.64, 0.82))
                return p
            }, width: 0.105, minimum: 1.3)
        case .mistral:
            .fill { rect in
                let u = min(rect.width, rect.height) / 5.0
                let ox = rect.midX - u * 2.5
                let oy = rect.midY - u * 2.0
                let blocks: [(Int, Int)] = [(0, 0), (4, 0), (0, 1), (1, 1), (3, 1), (4, 1), (0, 2), (2, 2), (4, 2), (0, 3), (4, 3)]
                var p = Path()
                for (c, r) in blocks {
                    p.addRect(CGRect(x: ox + CGFloat(c) * u, y: oy + CGFloat(r) * u, width: u, height: u))
                }
                return p
            }
        case .deepSeek:
            .fill { rect in
                var p = Path()
                p.move(to: rect.unit(0.08, 0.72))
                p.addCurve(to: rect.unit(0.86, 0.24), control1: rect.unit(0.24, 0.18), control2: rect.unit(0.64, 0.08))
                p.addCurve(to: rect.unit(0.92, 0.76), control1: rect.unit(0.74, 0.48), control2: rect.unit(0.84, 0.62))
                p.addQuadCurve(to: rect.unit(0.08, 0.72), control: rect.unit(0.48, 0.94))
                p.closeSubpath()
                return p
            }
        case .qwen:
            .fill { rect in
                let cx = rect.midX, cy = rect.midY
                let outer = min(rect.width, rect.height) * 0.48
                let inner = outer * 0.46
                var p = Path()
                for i in 0..<12 {
                    let angle = Double(i) * (.pi / 6.0) - (.pi / 2.0)
                    let radius = i.isMultiple(of: 2) ? outer : inner
                    let pt = CGPoint(x: cx + CGFloat(cos(angle)) * radius, y: cy + CGFloat(sin(angle)) * radius)
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                p.closeSubpath()
                return p
            }
        case .xAI:
            .fill { rect in
                var p = Path()
                // Main ascending slash, then the upper-left and lower-right counter-strokes.
                p.addPolyline([(0.14, 0.92), (0.72, 0.08), (0.90, 0.08), (0.32, 0.92)], in: rect, closed: true)
                p.addPolyline([(0.14, 0.12), (0.34, 0.12), (0.49, 0.38), (0.36, 0.50)], in: rect, closed: true)
                p.addPolyline([(0.60, 0.58), (0.74, 0.48), (0.90, 0.92), (0.70, 0.92)], in: rect, closed: true)
                return p
            }
        case .nous:
            .stroke({ rect in
                var p = Path()
                p.addPolyline([(0.16, 0.88), (0.16, 0.14), (0.84, 0.86), (0.84, 0.12)], in: rect)
                return p
            }, width: 0.11, minimum: 1.3)
        case .nvidia:
            .stroke({ rect in
                var p = Path()
                p.move(to: rect.unit(0.08, 0.52))
                p.addQuadCurve(to: rect.unit(0.92, 0.52), control: rect.unit(0.50, 0.06))
                p.addQuadCurve(to: rect.unit(0.24, 0.56), control: rect.unit(0.54, 0.94))
                p.addQuadCurve(to: rect.unit(0.72, 0.52), control: rect.unit(0.48, 0.28))
                return p
            }, width: 0.105, minimum: 1.2)
        case .groq:
            .symbol("bolt.fill")
        case .cerebras:
            .fill { rect in
                let cx = rect.midX, cy = rect.midY
                let r = min(rect.width, rect.height) * 0.46
                var p = Path()
                p.move(to: CGPoint(x: cx, y: cy - r))
                p.addLine(to: CGPoint(x: cx + r, y: cy))
                p.addLine(to: CGPoint(x: cx, y: cy + r))
                p.addLine(to: CGPoint(x: cx - r, y: cy))
                p.closeSubpath()
                return p
            }
        case .openRouter:
            .stroke({ rect in
                var p = Path()
                p.addPolyline([(0.12, 0.50), (0.46, 0.50), (0.84, 0.20)], in: rect)
                p.addPolyline([(0.46, 0.50), (0.84, 0.80)], in: rect)
                return p
            }, width: 0.10, minimum: 1.2)
        case .gitHub:
            .stroke({ rect in
                let r = min(rect.width, rect.height) * 0.12
                var p = Path()
                p.addCircle(at: rect.unit(0.24, 0.20), radius: r)
                p.addCircle(at: rect.unit(0.24, 0.80), radius: r)
                p.addCircle(at: rect.unit(0.76, 0.34), radius: r)
                p.addPolyline([(0.24, 0.32), (0.24, 0.68)], in: rect)
                p.move(to: rect.unit(0.76, 0.46))
                p.addQuadCurve(to: rect.unit(0.24, 0.68), control: rect.unit(0.76, 0.68))
                return p
            }, width: 0.10, minimum: 1.2)
        case .ollama:
            .fill { rect in
                let ear = CGSize(width: rect.width * 0.08, height: rect.width * 0.08)
                var p = Path()
                // Two ears + rounded head
                p.addRoundedRect(in: rect.unit(0.22, 0.08, 0.16, 0.36), cornerSize: ear)
                p.addRoundedRect(in: rect.unit(0.62, 0.08, 0.16, 0.36), cornerSize: ear)
                p.addRoundedRect(in: rect.unit(0.16, 0.32, 0.68, 0.58), cornerSize: CGSize(width: rect.width * 0.28, height: rect.width * 0.28))
                return p
            }
        case .lmStudio:
            .symbol("cube.fill")
        case .cohere:
            .fill { rect in
                let corner = CGSize(width: rect.height * 0.17, height: rect.height * 0.17)
                var p = Path()
                p.addRoundedRect(in: rect.unit(0.10, 0.12, 0.62, 0.34), cornerSize: corner)
                p.addRoundedRect(in: rect.unit(0.28, 0.54, 0.62, 0.34), cornerSize: corner)
                return p
            }
        case .microsoft:
            .fill { rect in
                let gap = min(rect.width, rect.height) * 0.12
                let cell = (min(rect.width, rect.height) - gap) / 2.0
                let ox = rect.midX - cell - gap / 2.0
                let oy = rect.midY - cell - gap / 2.0
                var p = Path()
                for r in 0..<2 {
                    for c in 0..<2 {
                        p.addRect(CGRect(x: ox + CGFloat(c) * (cell + gap), y: oy + CGFloat(r) * (cell + gap), width: cell, height: cell))
                    }
                }
                return p
            }
        case .perplexity:
            .stroke({ rect in
                let cx = rect.midX, cy = rect.midY
                let r = min(rect.width, rect.height) * 0.44
                var p = Path()
                for i in 0..<4 {
                    let angle = Double(i) * (.pi / 4.0)
                    let dx = CGFloat(cos(angle)) * r
                    let dy = CGFloat(sin(angle)) * r
                    p.move(to: CGPoint(x: cx - dx, y: cy - dy))
                    p.addLine(to: CGPoint(x: cx + dx, y: cy + dy))
                }
                return p
            }, width: 0.095, minimum: 1.1)
        case .baidu:
            .fill { rect in
                let r = min(rect.width, rect.height) * 0.10
                var p = Path()
                p.addEllipse(in: rect.unit(0.22, 0.48, 0.56, 0.42))
                for (x, y) in [(0.16, 0.32), (0.37, 0.18), (0.63, 0.18), (0.84, 0.32)] as [(CGFloat, CGFloat)] {
                    p.addCircle(at: rect.unit(x, y), radius: r)
                }
                return p
            }
        case .xiaomi:
            .stroke({ rect in
                var p = Path()
                p.addPolyline([(0.14, 0.86), (0.14, 0.22), (0.62, 0.22)], in: rect)
                p.addQuadCurve(to: rect.unit(0.72, 0.34), control: rect.unit(0.72, 0.22))
                p.addLine(to: rect.unit(0.72, 0.86))
                p.addPolyline([(0.43, 0.44), (0.43, 0.86)], in: rect)
                p.addPolyline([(0.90, 0.22), (0.90, 0.86)], in: rect)
                return p
            }, width: 0.11, minimum: 1.3)
        case .moonshot:
            .symbol("moon.fill")
        case .zhipu:
            .stroke({ rect in
                var p = Path()
                p.addPolyline([(0.16, 0.18), (0.84, 0.18), (0.16, 0.82), (0.84, 0.82)], in: rect)
                return p
            }, width: 0.11, minimum: 1.3)
        case .miniMax:
            .fill { rect in
                let w = rect.width, h = rect.height
                let barW = w * 0.20
                var p = Path()
                for (x, bh) in zip([0.12, 0.40, 0.68] as [CGFloat], [0.46, 0.84, 0.62] as [CGFloat]) {
                    let bhPx = h * bh
                    p.addRoundedRect(
                        in: CGRect(x: rect.minX + w * x, y: rect.minY + (h - bhPx) / 2, width: barW, height: bhPx),
                        cornerSize: CGSize(width: barW / 2, height: barW / 2)
                    )
                }
                return p
            }
        case .liquid:
            .symbol("drop.fill")
        case .stepFun:
            .fill { rect in
                let u = min(rect.width, rect.height) / 3.0
                let ox = rect.midX - u * 1.5
                let oy = rect.midY - u * 1.5
                var p = Path()
                p.addRect(CGRect(x: ox, y: oy + u * 2, width: u, height: u))
                p.addRect(CGRect(x: ox + u, y: oy + u, width: u, height: u * 2))
                p.addRect(CGRect(x: ox + u * 2, y: oy, width: u, height: u * 3))
                return p
            }
        case .apple:
            .symbol("apple.logo")
        case .generic:
            .symbol("sparkles")
        }
    }
}
