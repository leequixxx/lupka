import Foundation
import LupkaCore
import Testing

@testable import Lupka

private struct StubAPIKeyStore: APIKeyReading {
    let key: String

    func readAPIKey() throws -> String {
        key
    }
}

private struct MissingAPIKeyStore: APIKeyReading {
    func readAPIKey() throws -> String {
        throw KeychainAPIKeyError.notFound
    }
}

private final class CoreTranslationRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedConfig: OpenAiProviderConfig?
    private var recordedRequest: TranslationRequest?

    var config: OpenAiProviderConfig? {
        lock.withLock { recordedConfig }
    }

    var request: TranslationRequest? {
        lock.withLock { recordedRequest }
    }

    func record(config: OpenAiProviderConfig, request: TranslationRequest) {
        lock.withLock {
            recordedConfig = config
            recordedRequest = request
        }
    }
}

@Test @MainActor
func translationServiceReadsTheKeyAndPassesTheCompleteRequestToRust() async throws {
    let recorder = CoreTranslationRecorder()
    let expected = Translation(
        lemma: "miecz",
        translation: "меч",
        partOfSpeech: "noun, masculine",
        note: "instrumental singular"
    )
    let service = OpenAITranslationService(
        baseURL: "https://provider.example/v1",
        model: "test-model",
        reasoningEffort: "low",
        apiKeyStore: StubAPIKeyStore(key: "keychain-test-key")
    ) { config, request in
        recorder.record(config: config, request: request)
        return expected
    }
    let request = TranslationRequest(
        word: "mieczem",
        context: "Wojownik trzyma mieczem.",
        source: "Polish",
        target: "Russian"
    )

    let translation = try await service.translate(request)

    #expect(translation == expected)
    #expect(recorder.config?.baseUrl == "https://provider.example/v1")
    #expect(recorder.config?.apiKey == "keychain-test-key")
    #expect(recorder.config?.model == "test-model")
    #expect(recorder.config?.reasoningEffort == "low")
    #expect(recorder.request == request)
}

@Test @MainActor
func translationServiceDoesNotCallRustWhenTheKeyIsUnavailable() async {
    let recorder = CoreTranslationRecorder()
    let service = OpenAITranslationService(
        baseURL: "https://provider.example/v1",
        model: "test-model",
        apiKeyStore: MissingAPIKeyStore()
    ) { config, request in
        recorder.record(config: config, request: request)
        return Translation(lemma: "", translation: "", partOfSpeech: "", note: "")
    }

    let translation = try? await service.translate(
        TranslationRequest(word: "word", context: "context", source: "English", target: "Russian")
    )

    #expect(translation == nil)
    #expect(recorder.config == nil)
}
