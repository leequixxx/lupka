import Foundation
import LupkaCore
import Testing

@testable import Lupka

private struct StubAPIKeyStore: APIKeyReading {
    let key: String
    let onRead: @Sendable () -> Void

    init(key: String, onRead: @escaping @Sendable () -> Void = {}) {
        self.key = key
        self.onRead = onRead
    }

    func readAPIKey() throws -> String {
        onRead()
        return key
    }
}

private struct MissingAPIKeyStore: APIKeyReading {
    func readAPIKey() throws -> String {
        throw KeychainAPIKeyError.notFound
    }
}

private final class KeychainThreadRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedValues: [Bool] = []

    var values: [Bool] {
        lock.withLock { recordedValues }
    }

    func record() {
        lock.withLock {
            recordedValues.append(Thread.isMainThread)
        }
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
    let keychainThread = KeychainThreadRecorder()
    var events: [TranslationRequestEvent] = []
    var timestamps: [UInt64] = [2_000_000_000, 2_250_000_000]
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
        apiKeyStore: StubAPIKeyStore(key: "keychain-test-key", onRead: keychainThread.record),
        coreTranslate: { config, request in
            recorder.record(config: config, request: request)
            return expected
        },
        onEvent: { events.append($0) },
        now: { timestamps.removeFirst() }
    )
    let request = TranslationRequest(
        word: "mieczem",
        context: "Wojownik trzyma mieczem.",
        source: "Polish",
        target: "Russian"
    )

    let translation = try await service.translate(request)

    #expect(translation == expected)
    #expect(events == [.started, .finished(milliseconds: 250)])
    #expect(timestamps.isEmpty)
    #expect(keychainThread.values == [false])
    #expect(recorder.config?.baseUrl == "https://provider.example/v1")
    #expect(recorder.config?.apiKey == "keychain-test-key")
    #expect(recorder.config?.model == "test-model")
    #expect(recorder.config?.reasoningEffort == "low")
    #expect(recorder.request == request)
}

@Test @MainActor
func translationServiceDoesNotCallRustWhenTheKeyIsUnavailable() async {
    let recorder = CoreTranslationRecorder()
    var events: [TranslationRequestEvent] = []
    let service = OpenAITranslationService(
        baseURL: "https://provider.example/v1",
        model: "test-model",
        apiKeyStore: MissingAPIKeyStore()
    ) { config, request in
        recorder.record(config: config, request: request)
        return Translation(lemma: "", translation: "", partOfSpeech: "", note: "")
    } onEvent: {
        events.append($0)
    }

    let translation = try? await service.translate(
        TranslationRequest(word: "word", context: "context", source: "English", target: "Russian")
    )

    #expect(translation == nil)
    #expect(recorder.config == nil)
    #expect(events == [.started])
}

@Test @MainActor
func translationServiceReportsStartButNotFinishWhenTheProviderFails() async {
    var events: [TranslationRequestEvent] = []
    let service = OpenAITranslationService(
        baseURL: "https://provider.example/v1",
        model: "test-model",
        apiKeyStore: StubAPIKeyStore(key: "keychain-test-key"),
        coreTranslate: { _, _ in throw TranslationError.HttpStatus(500) },
        onEvent: { events.append($0) }
    )

    let translation = try? await service.translate(
        TranslationRequest(word: "word", context: "context", source: "English", target: "Russian")
    )

    #expect(translation == nil)
    #expect(events == [.started])
}
