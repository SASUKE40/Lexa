import SwiftUI
import Testing
@testable import Lexa

/// The table-driven brand marks must draw exactly the paths of the Shape types that they replaced.
struct ModelLogoEquivalenceTests {
    @Test func brandMarksDrawTheSamePaths() {
        let reference: [ModelBrand: (shape: any Shape, stroke: (CGFloat, CGFloat)?)] = [
            .google: (GeminiSparkleShape(), nil),
            .openAI: (OpenAIRosetteShape(), (0.085, 1.1)),
            .anthropic: (AnthropicMarkShape(), nil),
            .meta: (MetaLoopShape(), (0.105, 1.3)),
            .mistral: (MistralMShape(), nil),
            .deepSeek: (WaveFinShape(), nil),
            .qwen: (HexStarShape(), nil),
            .xAI: (XAISlashShape(), nil),
            .nous: (NousMarkShape(), (0.11, 1.3)),
            .nvidia: (NvidiaEyeShape(), (0.105, 1.2)),
            .cerebras: (CerebrasGridShape(), nil),
            .openRouter: (OpenRouterShape(), (0.10, 1.2)),
            .gitHub: (GitBranchShape(), (0.10, 1.2)),
            .ollama: (OllamaSilhouetteShape(), nil),
            .cohere: (CoherePebblesShape(), nil),
            .microsoft: (MicrosoftGridShape(), nil),
            .perplexity: (PerplexityPrismShape(), (0.095, 1.1)),
            .baidu: (BaiduPawShape(), nil),
            .xiaomi: (XiaomiArchShape(), (0.11, 1.3)),
            .zhipu: (ZhipuZShape(), (0.11, 1.3)),
            .miniMax: (MiniMaxBarsShape(), nil),
            .stepFun: (StepFunShape(), nil),
        ]
        let symbols: [ModelBrand: String] = [
            .groq: "bolt.fill", .lmStudio: "cube.fill", .moonshot: "moon.fill", .liquid: "drop.fill", .generic: "sparkles",
        ]
        let rects = [
            CGRect(x: 0, y: 0, width: 10.24, height: 10.24),
            CGRect(x: 0, y: 0, width: 15.36, height: 15.36),
            CGRect(x: 3, y: 5, width: 17, height: 11.5),
            CGRect(x: -2.5, y: 7.25, width: 9, height: 21),
        ]
        for brand in ModelBrand.allCases {
            switch brand.glyph {
            case .symbol(let name):
                #expect(symbols[brand] == name, "\(brand)")
                #expect(reference[brand] == nil, "\(brand)")
            case .fill(let draw):
                #expect(reference[brand] != nil && reference[brand]?.stroke == nil, "\(brand)")
                for rect in rects { expectSame(draw(rect), reference[brand]?.shape.path(in: rect), brand) }
            case .stroke(let draw, let width, let minimum):
                #expect(reference[brand]?.stroke?.0 == width && reference[brand]?.stroke?.1 == minimum, "\(brand)")
                for rect in rects { expectSame(draw(rect), reference[brand]?.shape.path(in: rect), brand) }
            }
        }
    }

    private func expectSame(_ path: Path, _ old: Path?, _ brand: ModelBrand) {
        #expect(path == old, "\(brand)")
        #expect(path.description == old?.description, "\(brand)")
    }
}

// MARK: - Shape types before the change (reference copies)

// MARK: - Vector Brand Shapes

nonisolated private struct GeminiSparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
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
}

nonisolated private struct OpenAIRosetteShape: Shape {
    func path(in rect: CGRect) -> Path {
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
    }
}

nonisolated private struct AnthropicMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        // Left A-leg + crossbar
        p.move(to: CGPoint(x: x0 + w * 0.06, y: y0 + h * 0.92))
        p.addLine(to: CGPoint(x: x0 + w * 0.34, y: y0 + h * 0.08))
        p.addLine(to: CGPoint(x: x0 + w * 0.49, y: y0 + h * 0.08))
        p.addLine(to: CGPoint(x: x0 + w * 0.72, y: y0 + h * 0.92))
        p.addLine(to: CGPoint(x: x0 + w * 0.56, y: y0 + h * 0.92))
        p.addLine(to: CGPoint(x: x0 + w * 0.50, y: y0 + h * 0.70))
        p.addLine(to: CGPoint(x: x0 + w * 0.27, y: y0 + h * 0.70))
        p.addLine(to: CGPoint(x: x0 + w * 0.21, y: y0 + h * 0.92))
        p.closeSubpath()
        // Right parallel diagonal slash
        p.move(to: CGPoint(x: x0 + w * 0.62, y: y0 + h * 0.08))
        p.addLine(to: CGPoint(x: x0 + w * 0.77, y: y0 + h * 0.08))
        p.addLine(to: CGPoint(x: x0 + w * 0.97, y: y0 + h * 0.92))
        p.addLine(to: CGPoint(x: x0 + w * 0.82, y: y0 + h * 0.92))
        p.closeSubpath()
        return p
    }
}

nonisolated private struct MetaLoopShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        p.move(to: CGPoint(x: x0 + w * 0.50, y: y0 + h * 0.50))
        p.addCurve(
            to: CGPoint(x: x0 + w * 0.08, y: y0 + h * 0.55),
            control1: CGPoint(x: x0 + w * 0.36, y: y0 + h * 0.15),
            control2: CGPoint(x: x0 + w * 0.08, y: y0 + h * 0.15)
        )
        p.addCurve(
            to: CGPoint(x: x0 + w * 0.50, y: y0 + h * 0.50),
            control1: CGPoint(x: x0 + w * 0.08, y: y0 + h * 0.90),
            control2: CGPoint(x: x0 + w * 0.36, y: y0 + h * 0.82)
        )
        p.addCurve(
            to: CGPoint(x: x0 + w * 0.92, y: y0 + h * 0.55),
            control1: CGPoint(x: x0 + w * 0.64, y: y0 + h * 0.15),
            control2: CGPoint(x: x0 + w * 0.92, y: y0 + h * 0.15)
        )
        p.addCurve(
            to: CGPoint(x: x0 + w * 0.50, y: y0 + h * 0.50),
            control1: CGPoint(x: x0 + w * 0.92, y: y0 + h * 0.90),
            control2: CGPoint(x: x0 + w * 0.64, y: y0 + h * 0.82)
        )
        return p
    }
}

nonisolated private struct MistralMShape: Shape {
    func path(in rect: CGRect) -> Path {
        let u = min(rect.width, rect.height) / 5.0
        let ox = rect.midX - u * 2.5
        let oy = rect.midY - u * 2.0
        let blocks: [(Int, Int)] = [
            (0, 0), (4, 0),
            (0, 1), (1, 1), (3, 1), (4, 1),
            (0, 2), (2, 2), (4, 2),
            (0, 3), (4, 3),
        ]
        var p = Path()
        for (c, r) in blocks {
            p.addRect(CGRect(x: ox + CGFloat(c) * u, y: oy + CGFloat(r) * u, width: u, height: u))
        }
        return p
    }
}

nonisolated private struct WaveFinShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        p.move(to: CGPoint(x: x0 + w * 0.08, y: y0 + h * 0.72))
        p.addCurve(
            to: CGPoint(x: x0 + w * 0.86, y: y0 + h * 0.24),
            control1: CGPoint(x: x0 + w * 0.24, y: y0 + h * 0.18),
            control2: CGPoint(x: x0 + w * 0.64, y: y0 + h * 0.08)
        )
        p.addCurve(
            to: CGPoint(x: x0 + w * 0.92, y: y0 + h * 0.76),
            control1: CGPoint(x: x0 + w * 0.74, y: y0 + h * 0.48),
            control2: CGPoint(x: x0 + w * 0.84, y: y0 + h * 0.62)
        )
        p.addQuadCurve(to: CGPoint(x: x0 + w * 0.08, y: y0 + h * 0.72), control: CGPoint(x: x0 + w * 0.48, y: y0 + h * 0.94))
        p.closeSubpath()
        return p
    }
}

nonisolated private struct HexStarShape: Shape {
    func path(in rect: CGRect) -> Path {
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
}

nonisolated private struct XAISlashShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        // Main ascending slash
        p.move(to: CGPoint(x: x0 + w * 0.14, y: y0 + h * 0.92))
        p.addLine(to: CGPoint(x: x0 + w * 0.72, y: y0 + h * 0.08))
        p.addLine(to: CGPoint(x: x0 + w * 0.90, y: y0 + h * 0.08))
        p.addLine(to: CGPoint(x: x0 + w * 0.32, y: y0 + h * 0.92))
        p.closeSubpath()
        // Counter-stroke upper-left
        p.move(to: CGPoint(x: x0 + w * 0.14, y: y0 + h * 0.12))
        p.addLine(to: CGPoint(x: x0 + w * 0.34, y: y0 + h * 0.12))
        p.addLine(to: CGPoint(x: x0 + w * 0.49, y: y0 + h * 0.38))
        p.addLine(to: CGPoint(x: x0 + w * 0.36, y: y0 + h * 0.50))
        p.closeSubpath()
        // Counter-stroke lower-right
        p.move(to: CGPoint(x: x0 + w * 0.60, y: y0 + h * 0.58))
        p.addLine(to: CGPoint(x: x0 + w * 0.74, y: y0 + h * 0.48))
        p.addLine(to: CGPoint(x: x0 + w * 0.90, y: y0 + h * 0.92))
        p.addLine(to: CGPoint(x: x0 + w * 0.70, y: y0 + h * 0.92))
        p.closeSubpath()
        return p
    }
}

nonisolated private struct NousMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        p.move(to: CGPoint(x: x0 + w * 0.16, y: y0 + h * 0.88))
        p.addLine(to: CGPoint(x: x0 + w * 0.16, y: y0 + h * 0.14))
        p.addLine(to: CGPoint(x: x0 + w * 0.84, y: y0 + h * 0.86))
        p.addLine(to: CGPoint(x: x0 + w * 0.84, y: y0 + h * 0.12))
        return p
    }
}

nonisolated private struct NvidiaEyeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        p.move(to: CGPoint(x: x0 + w * 0.08, y: y0 + h * 0.52))
        p.addQuadCurve(to: CGPoint(x: x0 + w * 0.92, y: y0 + h * 0.52), control: CGPoint(x: x0 + w * 0.50, y: y0 + h * 0.06))
        p.addQuadCurve(to: CGPoint(x: x0 + w * 0.24, y: y0 + h * 0.56), control: CGPoint(x: x0 + w * 0.54, y: y0 + h * 0.94))
        p.addQuadCurve(to: CGPoint(x: x0 + w * 0.72, y: y0 + h * 0.52), control: CGPoint(x: x0 + w * 0.48, y: y0 + h * 0.28))
        return p
    }
}

nonisolated private struct CerebrasGridShape: Shape {
    func path(in rect: CGRect) -> Path {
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
}

nonisolated private struct OpenRouterShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        p.move(to: CGPoint(x: x0 + w * 0.12, y: y0 + h * 0.50))
        p.addLine(to: CGPoint(x: x0 + w * 0.46, y: y0 + h * 0.50))
        p.addLine(to: CGPoint(x: x0 + w * 0.84, y: y0 + h * 0.20))
        p.move(to: CGPoint(x: x0 + w * 0.46, y: y0 + h * 0.50))
        p.addLine(to: CGPoint(x: x0 + w * 0.84, y: y0 + h * 0.80))
        return p
    }
}

nonisolated private struct GitBranchShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        let r = min(w, h) * 0.12
        var p = Path()
        p.addEllipse(in: CGRect(x: x0 + w * 0.24 - r, y: y0 + h * 0.20 - r, width: r * 2, height: r * 2))
        p.addEllipse(in: CGRect(x: x0 + w * 0.24 - r, y: y0 + h * 0.80 - r, width: r * 2, height: r * 2))
        p.addEllipse(in: CGRect(x: x0 + w * 0.76 - r, y: y0 + h * 0.34 - r, width: r * 2, height: r * 2))
        p.move(to: CGPoint(x: x0 + w * 0.24, y: y0 + h * 0.32))
        p.addLine(to: CGPoint(x: x0 + w * 0.24, y: y0 + h * 0.68))
        p.move(to: CGPoint(x: x0 + w * 0.76, y: y0 + h * 0.46))
        p.addQuadCurve(to: CGPoint(x: x0 + w * 0.24, y: y0 + h * 0.68), control: CGPoint(x: x0 + w * 0.76, y: y0 + h * 0.68))
        return p
    }
}

nonisolated private struct OllamaSilhouetteShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        // Two ears + rounded head
        p.addRoundedRect(in: CGRect(x: x0 + w * 0.22, y: y0 + h * 0.08, width: w * 0.16, height: h * 0.36), cornerSize: CGSize(width: w * 0.08, height: w * 0.08))
        p.addRoundedRect(in: CGRect(x: x0 + w * 0.62, y: y0 + h * 0.08, width: w * 0.16, height: h * 0.36), cornerSize: CGSize(width: w * 0.08, height: w * 0.08))
        p.addRoundedRect(in: CGRect(x: x0 + w * 0.16, y: y0 + h * 0.32, width: w * 0.68, height: h * 0.58), cornerSize: CGSize(width: w * 0.28, height: w * 0.28))
        return p
    }
}

nonisolated private struct CoherePebblesShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        p.addRoundedRect(in: CGRect(x: x0 + w * 0.10, y: y0 + h * 0.12, width: w * 0.62, height: h * 0.34), cornerSize: CGSize(width: h * 0.17, height: h * 0.17))
        p.addRoundedRect(in: CGRect(x: x0 + w * 0.28, y: y0 + h * 0.54, width: w * 0.62, height: h * 0.34), cornerSize: CGSize(width: h * 0.17, height: h * 0.17))
        return p
    }
}

nonisolated private struct MicrosoftGridShape: Shape {
    func path(in rect: CGRect) -> Path {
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
}

nonisolated private struct PerplexityPrismShape: Shape {
    func path(in rect: CGRect) -> Path {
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
    }
}

nonisolated private struct BaiduPawShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        p.addEllipse(in: CGRect(x: x0 + w * 0.22, y: y0 + h * 0.48, width: w * 0.56, height: h * 0.42))
        let toes: [(CGFloat, CGFloat)] = [(0.16, 0.32), (0.37, 0.18), (0.63, 0.18), (0.84, 0.32)]
        let r = min(w, h) * 0.10
        for (tx, ty) in toes {
            p.addEllipse(in: CGRect(x: x0 + w * tx - r, y: y0 + h * ty - r, width: r * 2, height: r * 2))
        }
        return p
    }
}

nonisolated private struct XiaomiArchShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        p.move(to: CGPoint(x: x0 + w * 0.14, y: y0 + h * 0.86))
        p.addLine(to: CGPoint(x: x0 + w * 0.14, y: y0 + h * 0.22))
        p.addLine(to: CGPoint(x: x0 + w * 0.62, y: y0 + h * 0.22))
        p.addQuadCurve(to: CGPoint(x: x0 + w * 0.72, y: y0 + h * 0.34), control: CGPoint(x: x0 + w * 0.72, y: y0 + h * 0.22))
        p.addLine(to: CGPoint(x: x0 + w * 0.72, y: y0 + h * 0.86))
        p.move(to: CGPoint(x: x0 + w * 0.43, y: y0 + h * 0.44))
        p.addLine(to: CGPoint(x: x0 + w * 0.43, y: y0 + h * 0.86))
        p.move(to: CGPoint(x: x0 + w * 0.90, y: y0 + h * 0.22))
        p.addLine(to: CGPoint(x: x0 + w * 0.90, y: y0 + h * 0.86))
        return p
    }
}

nonisolated private struct ZhipuZShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        var p = Path()
        p.move(to: CGPoint(x: x0 + w * 0.16, y: y0 + h * 0.18))
        p.addLine(to: CGPoint(x: x0 + w * 0.84, y: y0 + h * 0.18))
        p.addLine(to: CGPoint(x: x0 + w * 0.16, y: y0 + h * 0.82))
        p.addLine(to: CGPoint(x: x0 + w * 0.84, y: y0 + h * 0.82))
        return p
    }
}

nonisolated private struct MiniMaxBarsShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        let barW = w * 0.20
        let heights: [CGFloat] = [0.46, 0.84, 0.62]
        let xs: [CGFloat] = [0.12, 0.40, 0.68]
        var p = Path()
        for (x, bh) in zip(xs, heights) {
            let bhPx = h * bh
            p.addRoundedRect(
                in: CGRect(x: x0 + w * x, y: y0 + (h - bhPx) / 2, width: barW, height: bhPx),
                cornerSize: CGSize(width: barW / 2, height: barW / 2)
            )
        }
        return p
    }
}

nonisolated private struct StepFunShape: Shape {
    func path(in rect: CGRect) -> Path {
        let u = min(rect.width, rect.height) / 3.0
        let ox = rect.midX - u * 1.5
        let oy = rect.midY - u * 1.5
        var p = Path()
        p.addRect(CGRect(x: ox, y: oy + u * 2, width: u, height: u))
        p.addRect(CGRect(x: ox + u, y: oy + u, width: u, height: u * 2))
        p.addRect(CGRect(x: ox + u * 2, y: oy, width: u, height: u * 3))
        return p
    }
}
