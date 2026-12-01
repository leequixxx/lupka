import LupkaCore

enum TranslationRequestEvent: Equatable {
    case started
    case finished
}

@MainActor
protocol Translating {
    func translate(_ request: TranslationRequest) async throws -> Translation
}

@MainActor
struct OpenAITranslationService: Translating {
    typealias CoreTranslate = @Sendable (OpenAiProviderConfig, TranslationRequest) throws -> Translation

    private let baseURL: String
    private let model: String
    private let reasoningEffort: String?
    private let apiKeyStore: any APIKeyReading
    private let coreTranslate: CoreTranslate
    private let onEvent: (TranslationRequestEvent) -> Void

    init(
        baseURL: String,
        model: String,
        reasoningEffort: String? = nil,
        apiKeyStore: any APIKeyReading,
        coreTranslate: @escaping CoreTranslate = translateWithOpenai,
        onEvent: @escaping (TranslationRequestEvent) -> Void = { _ in }
    ) {
        self.baseURL = baseURL
        self.model = model
        self.reasoningEffort = reasoningEffort
        self.apiKeyStore = apiKeyStore
        self.coreTranslate = coreTranslate
        self.onEvent = onEvent
    }

    func translate(_ request: TranslationRequest) async throws -> Translation {
        onEvent(.started)
        let apiKeyStore = apiKeyStore
        let apiKey = try await Task.detached(priority: .userInitiated) {
            try apiKeyStore.readAPIKey()
        }.value
        let config = OpenAiProviderConfig(
            baseUrl: baseURL,
            apiKey: apiKey,
            model: model,
            reasoningEffort: reasoningEffort
        )
        let coreTranslate = coreTranslate
        let translation = try await Task.detached(priority: .userInitiated) {
            try coreTranslate(config, request)
        }.value
        onEvent(.finished)
        return translation
    }
}
