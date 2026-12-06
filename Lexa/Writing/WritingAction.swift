import Foundation

nonisolated enum Tone: String, CaseIterable, Identifiable, Sendable {
    case formal, friendly, concise, confident

    var id: String { rawValue }

    var title: String { PromptCatalog.shared.tone(rawValue).title }

    var instruction: String { PromptCatalog.shared.tone(rawValue).instruction }
}

nonisolated enum WritingAction: Hashable, Sendable, Identifiable {
    case fix
    case improve
    case tone(Tone)
    case translate(String)

    static var languages: [String] { PromptCatalog.shared.languages }

    /// Actions offered as the "default action" preference (translate uses the preferred language).
    static let defaultChoices: [WritingAction] = [.fix, .improve] + Tone.allCases.map { .tone($0) }

    var id: String {
        switch self {
        case .fix: "fix"
        case .improve: "improve"
        case .tone(let tone): "tone.\(tone.rawValue)"
        case .translate: "translate"
        }
    }

    init?(id: String, language: String) {
        switch id {
        case "fix": self = .fix
        case "improve": self = .improve
        case "translate": self = .translate(language)
        default:
            guard id.hasPrefix("tone."), let tone = Tone(rawValue: String(id.dropFirst(5))) else { return nil }
            self = .tone(tone)
        }
    }

    var title: String {
        switch self {
        case .fix: "Correct"
        case .improve: "Make Clear"
        case .tone(let tone): tone.title
        case .translate(let language): "Translate to \(language)"
        }
    }

    var help: String {
        switch self {
        case .fix: "Correct the grammar, spelling, and punctuation"
        case .improve: "Write the text again in ASD-STE100 Simplified Technical English"
        case .tone(let tone): "Change the text to a \(tone.title.lowercased()) tone"
        case .translate(let language): "Translate the text into \(language)"
        }
    }

    var symbol: String {
        switch self {
        case .fix: "checkmark.circle"
        case .improve: "wand.and.sparkles"
        case .tone: "theatermasks"
        case .translate: "globe"
        }
    }

    /// Translations don't share words with the source, so a diff is noise.
    var showsDiff: Bool {
        if case .translate = self { return false }
        return true
    }

    /// The key of this action in `catalog/prompts.json`.
    var catalogKey: String {
        switch self {
        case .fix: "fix"
        case .improve: "improve"
        case .tone: "tone"
        case .translate: "translate"
        }
    }

    var temperature: Double { PromptCatalog.shared.action(catalogKey).temperature }

    var instruction: String {
        let template = PromptCatalog.shared.action(catalogKey).instruction
        switch self {
        case .fix, .improve: return template
        case .tone(let tone): return template.replacingOccurrences(of: "{tone}", with: tone.instruction)
        case .translate(let language): return template.replacingOccurrences(of: "{language}", with: language)
        }
    }
}

nonisolated enum PromptBuilder {
    static var rules: String { PromptCatalog.shared.rules }

    static func system(for action: WritingAction) -> String {
        rules + PromptCatalog.shared.taskPrefix + action.instruction
    }

    static func user(for text: String) -> String {
        PromptCatalog.shared.textTemplate.replacingOccurrences(of: "{text}", with: text)
    }

    static func request(action: WritingAction, text: String, model: String) -> LLMRequest {
        LLMRequest(system: system(for: action), user: user(for: text), temperature: action.temperature, model: model)
    }
}

/// The prompts from `catalog/prompts.json`, shared with the Windows and Linux app.
nonisolated struct PromptCatalog: Decodable, Sendable {
    struct Action: Decodable, Sendable {
        let temperature: Double
        let instruction: String
    }

    struct ToneEntry: Decodable, Sendable {
        let id: String
        let title: String
        let instruction: String
    }

    let version: Int
    let rules: String
    let taskPrefix: String
    let textTemplate: String
    let actions: [String: Action]
    let tones: [ToneEntry]
    let languages: [String]

    static let shared: PromptCatalog = {
        do {
            return try JSONDecoder().decode(PromptCatalog.self, from: SharedCatalog.data(named: "prompts"))
        } catch {
            fatalError("prompts.json is not valid: \(error)")
        }
    }()

    func action(_ key: String) -> Action {
        guard let action = actions[key] else { fatalError("prompts.json has no action \"\(key)\".") }
        return action
    }

    func tone(_ id: String) -> ToneEntry {
        guard let tone = tones.first(where: { $0.id == id }) else { fatalError("prompts.json has no tone \"\(id)\".") }
        return tone
    }
}
