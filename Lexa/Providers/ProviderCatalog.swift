import Foundation

/// Reads the shared catalogs (`catalog/*.json` in the repository). The Mac app and the Windows and Linux app
/// read the same files, so a provider or a prompt changes in one place.
nonisolated enum SharedCatalog {
    /// The JSON file from the app bundle. `Lexa/Catalog` has symbolic links to `catalog/`.
    static func data(named name: String, bundle: Bundle = .main) -> Data {
        guard let url = bundle.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { fatalError("Lexa.app has no \(name).json resource.") }
        return data
    }
}

nonisolated struct ProviderCatalogFile: Decodable {
    let version: Int
    let providers: [Provider]
}

nonisolated enum ProviderCatalog {
    static func load(bundle: Bundle = .main) -> [Provider] {
        do {
            return try decode(SharedCatalog.data(named: "providers", bundle: bundle))
        } catch {
            fatalError("providers.json is not valid: \(error)")
        }
    }

    static func decode(_ data: Data) throws -> [Provider] {
        try JSONDecoder().decode(ProviderCatalogFile.self, from: data).providers.map(applyLocalModels)
    }

    /// The Codex CLI keeps the model list of the signed-in account on this Mac. Use it when it is available.
    private static func applyLocalModels(_ provider: Provider) -> Provider {
        guard provider.kind == .codexCLI else { return provider }
        let models = CodexModels.cached()
        guard !models.isEmpty else { return provider }
        var provider = provider
        provider.suggestedModels = models
        provider.defaultModel = models[0]
        return provider
    }
}

nonisolated extension Provider: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, name, kind, group, baseURL, defaultModel, suggestedModels, keyURL, needsKey, keyIsOptional, note
        case extraHeaders, keyHeader, editableBaseURL, acceptsStreamUsage, executable, signIn
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            name: try c.decode(String.self, forKey: .name),
            kind: try c.decode(ProviderKind.self, forKey: .kind),
            group: try c.decode(ProviderGroup.self, forKey: .group),
            baseURL: try c.decodeIfPresent(String.self, forKey: .baseURL) ?? "",
            defaultModel: try c.decodeIfPresent(String.self, forKey: .defaultModel) ?? "",
            suggestedModels: try c.decodeIfPresent([String].self, forKey: .suggestedModels) ?? [],
            keyURL: try c.decodeIfPresent(String.self, forKey: .keyURL).flatMap(URL.init(string:)),
            needsKey: try c.decodeIfPresent(Bool.self, forKey: .needsKey) ?? false,
            keyIsOptional: try c.decodeIfPresent(Bool.self, forKey: .keyIsOptional) ?? false,
            note: try c.decodeIfPresent(String.self, forKey: .note) ?? "",
            extraHeaders: try c.decodeIfPresent([String: String].self, forKey: .extraHeaders) ?? [:],
            keyHeader: try c.decodeIfPresent(String.self, forKey: .keyHeader),
            editableBaseURL: try c.decodeIfPresent(Bool.self, forKey: .editableBaseURL) ?? false,
            acceptsStreamUsage: try c.decodeIfPresent(Bool.self, forKey: .acceptsStreamUsage) ?? true,
            executable: try c.decodeIfPresent(String.self, forKey: .executable) ?? "",
            signIn: try c.decodeIfPresent([SignInMethod].self, forKey: .signIn) ?? []
        )
    }
}
