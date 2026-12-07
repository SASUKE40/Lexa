import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Uses the Apple Intelligence model on this Mac (Foundation Models framework). No network, no key.
nonisolated struct AppleOnDeviceBackend: LLMBackend {
    static let unavailableMessage = "Apple Intelligence is not available on this Mac."

    /// True when the Apple Intelligence model on this Mac is ready to use now.
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        availabilityProblem() == nil
        #else
        false
        #endif
    }

    func stream(_ request: LLMRequest) -> AsyncThrowingStream<TextUpdate, Error> {
        Self.makeStream { continuation in
            #if canImport(FoundationModels)
            if let problem = Self.availabilityProblem() { throw LLMError(problem) }
            let session = LanguageModelSession(instructions: request.system)
            let options = GenerationOptions(temperature: request.temperature)
            do {
                for try await snapshot in session.streamResponse(to: request.user, options: options) {
                    continuation.yield(.replace(snapshot.content))
                }
            } catch let error as LanguageModelSession.GenerationError {
                throw LLMError(Self.friendly(error))
            }
            #else
            throw LLMError(Self.unavailableMessage)
            #endif
        }
    }

    func test() async -> BackendStatus {
        #if canImport(FoundationModels)
        if let problem = Self.availabilityProblem() { return .problem(problem) }
        do {
            let elapsed = try await ping(model: "")
            return .ready("Ready. Time: \(elapsed).")
        } catch {
            return .problem(error.localizedDescription)
        }
        #else
        return .problem(Self.unavailableMessage)
        #endif
    }

    func listModels() async throws -> [ModelInfo] {
        [ModelInfo(id: "default")]
    }

    #if canImport(FoundationModels)
    static func availabilityProblem() -> String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(.deviceNotEligible):
            return "This Mac cannot use Apple Intelligence. Select a different provider."
        case .unavailable(.appleIntelligenceNotEnabled):
            return "Apple Intelligence is off. Turn it on in System Settings → Apple Intelligence & Siri."
        case .unavailable(.modelNotReady):
            return "The Apple Intelligence model is not ready. macOS can still be downloading it. Try again later."
        default:
            return unavailableMessage
        }
    }

    static func friendly(_ error: LanguageModelSession.GenerationError) -> String {
        switch error {
        case .exceededContextWindowSize:
            return "The text is too long for the Apple Intelligence model. Select less text, or select a different provider."
        case .guardrailViolation:
            return "The Apple Intelligence model did not accept this text. Select a different provider."
        case .unsupportedLanguageOrLocale:
            return "The Apple Intelligence model does not support this language. Select a different provider."
        default:
            return error.localizedDescription
        }
    }
    #endif
}
