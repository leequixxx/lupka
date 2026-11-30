import LupkaCore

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

    init(
        baseURL: String,
        model: String,
        reasoningEffort: String? = nil,
        apiKeyStore: any APIKeyReading,
        coreTranslate: @escaping CoreTranslate = translateWithOpenai
    ) {
        self.baseURL = baseURL
        self.model = model
        self.reasoningEffort = reasoningEffort
        self.apiKeyStore = apiKeyStore
        self.coreTranslate = coreTranslate
    }

    func translate(_ request: TranslationRequest) async throws -> Translation {
        let apiKey = try apiKeyStore.readAPIKey()
        let config = OpenAiProviderConfig(
            baseUrl: baseURL,
            apiKey: apiKey,
            model: model,
            reasoningEffort: reasoningEffort
        )
        let coreTranslate = coreTranslate
        return try await Task.detached(priority: .userInitiated) {
            try coreTranslate(config, request)
        }.value
    }
}
