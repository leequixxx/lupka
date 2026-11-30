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
    private let apiKeyStore: any APIKeyReading
    private let coreTranslate: CoreTranslate

    init(
        baseURL: String,
        model: String,
        apiKeyStore: any APIKeyReading,
        coreTranslate: @escaping CoreTranslate = translateWithOpenai
    ) {
        self.baseURL = baseURL
        self.model = model
        self.apiKeyStore = apiKeyStore
        self.coreTranslate = coreTranslate
    }

    func translate(_ request: TranslationRequest) async throws -> Translation {
        let apiKey = try apiKeyStore.readAPIKey()
        let config = OpenAiProviderConfig(baseUrl: baseURL, apiKey: apiKey, model: model)
        let coreTranslate = coreTranslate
        return try await Task.detached(priority: .userInitiated) {
            try coreTranslate(config, request)
        }.value
    }
}
