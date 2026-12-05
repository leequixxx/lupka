import Foundation
import LupkaCore

enum TranslationRequestEvent: Equatable {
    case started
    case finished(milliseconds: UInt64)
}

@MainActor
protocol Translating {
    func translate(_ request: TranslationRequest, allowingKeychainInteraction: Bool) async throws -> Translation
}

extension Translating {
    func translate(_ request: TranslationRequest) async throws -> Translation {
        try await translate(request, allowingKeychainInteraction: false)
    }
}

@MainActor
struct OpenAITranslationService: Translating {
    typealias CoreTranslate = @Sendable (OpenAiProviderConfig, TranslationRequest) throws -> Translation

    enum Authentication: String {
        case keychain
        case unauthenticated = "none"
    }

    private let baseURL: String
    private let model: String
    private let reasoningEffort: String?
    private let authentication: Authentication?
    private let apiKeyStore: any APIKeyReading
    private let now: () -> UInt64
    private let coreTranslate: CoreTranslate
    private let onEvent: (TranslationRequestEvent) -> Void

    init(
        baseURL: String,
        model: String,
        reasoningEffort: String? = nil,
        authentication: Authentication? = .keychain,
        apiKeyStore: any APIKeyReading,
        coreTranslate: @escaping CoreTranslate = translateWithOpenai,
        onEvent: @escaping (TranslationRequestEvent) -> Void = { _ in },
        now: @escaping () -> UInt64 = { DispatchTime.now().uptimeNanoseconds }
    ) {
        self.baseURL = baseURL
        self.model = model
        self.reasoningEffort = reasoningEffort
        self.authentication = authentication
        self.apiKeyStore = apiKeyStore
        self.now = now
        self.coreTranslate = coreTranslate
        self.onEvent = onEvent
    }

    func translate(
        _ request: TranslationRequest,
        allowingKeychainInteraction: Bool
    ) async throws -> Translation {
        let startedAt = now()
        onEvent(.started)
        guard let authentication else {
            throw TranslationError.InvalidConfiguration("LUPKA_OPENAI_AUTH must be keychain or none")
        }
        let baseURL = baseURL
        let model = model
        let reasoningEffort = reasoningEffort
        let apiKeyStore = apiKeyStore
        let coreTranslate = coreTranslate
        let translation = try await Task.detached(priority: .userInitiated) {
            let apiKey = authentication == .keychain
                ? try apiKeyStore.readAPIKey(allowingInteraction: allowingKeychainInteraction)
                : nil
            return try coreTranslate(
                OpenAiProviderConfig(
                    baseUrl: baseURL,
                    apiKey: apiKey,
                    model: model,
                    reasoningEffort: reasoningEffort
                ),
                request
            )
        }.value
        onEvent(.finished(milliseconds: (now() - startedAt) / 1_000_000))
        return translation
    }
}
