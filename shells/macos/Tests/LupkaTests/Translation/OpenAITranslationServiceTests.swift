import Foundation
import LupkaCore
import Testing

@testable import Lupka

private struct StubAPIKeyStore: APIKeyReading {
    let key: String?
    let onRead: @Sendable () -> Void
    let onInteraction: @Sendable (Bool) -> Void

    init(
        key: String?,
        onRead: @escaping @Sendable () -> Void = {},
        onInteraction: @escaping @Sendable (Bool) -> Void = { _ in }
    ) {
        self.key = key
        self.onRead = onRead
        self.onInteraction = onInteraction
    }

    func readAPIKey(allowingInteraction: Bool) throws -> String {
        onRead()
        onInteraction(allowingInteraction)
        guard let key else {
            throw KeychainAPIKeyError.notFound
        }
        return key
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

private final class KeychainInteractionRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedValues: [Bool] = []

    var values: [Bool] {
        lock.withLock { recordedValues }
    }

    func record(_ allowingInteraction: Bool) {
        lock.withLock {
            recordedValues.append(allowingInteraction)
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
func keychainInteractionIsDeniedForLookupAndAllowedOnlyForExplicitAuthorization() async throws {
    let interactionRecorder = KeychainInteractionRecorder()
    let service = OpenAITranslationService(
        baseURL: "https://provider.example/v1",
        model: "test-model",
        apiKeyStore: StubAPIKeyStore(
            key: "keychain-test-key",
            onInteraction: interactionRecorder.record
        ),
        coreTranslate: { _, _ in
            Translation(lemma: "word", translation: "слово", partOfSpeech: "noun", note: "")
        }
    )
    let request = TranslationRequest(word: "word", context: "context", source: "English", target: "Russian")

    _ = try await service.translate(request)
    _ = try await service.translate(request, allowingKeychainInteraction: true)

    #expect(interactionRecorder.values == [false, true])
}

@Test @MainActor
func translationServiceDoesNotCallRustWhenTheKeyIsUnavailable() async {
    let recorder = CoreTranslationRecorder()
    var events: [TranslationRequestEvent] = []
    let service = OpenAITranslationService(
        baseURL: "https://provider.example/v1",
        model: "test-model",
        apiKeyStore: StubAPIKeyStore(key: nil)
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

@Test(
    arguments: ["http://127.0.0.1:1234/v1", "http://192.168.1.10:1234/v1"],
    [nil, "hosted-test-key"] as [String?]
)
@MainActor
func unauthenticatedTranslationSkipsKeychain(baseURL: String, storedKey: String?) async throws {
    let keyReads = KeychainThreadRecorder()
    let recorder = CoreTranslationRecorder()
    let expected = Translation(lemma: "word", translation: "слово", partOfSpeech: "noun", note: "")
    let service = OpenAITranslationService(
        baseURL: baseURL,
        model: "test-model",
        authentication: .unauthenticated,
        apiKeyStore: StubAPIKeyStore(key: storedKey, onRead: keyReads.record),
        coreTranslate: { config, request in
            recorder.record(config: config, request: request)
            return expected
        }
    )

    let translation = try await service.translate(
        TranslationRequest(word: "word", context: "context", source: "English", target: "Russian")
    )

    #expect(translation == expected)
    #expect(keyReads.values.isEmpty)
    #expect(recorder.config?.baseUrl == baseURL)
    #expect(recorder.config?.apiKey == nil)
}

@Test @MainActor
func invalidAuthenticationSkipsKeychainAndTranslation() async {
    let keyReads = KeychainThreadRecorder()
    let recorder = CoreTranslationRecorder()
    let service = OpenAITranslationService(
        baseURL: "https://provider.example/v1",
        model: "test-model",
        authentication: .init(rawValue: "invalid"),
        apiKeyStore: StubAPIKeyStore(key: "hosted-test-key", onRead: keyReads.record),
        coreTranslate: { config, request in
            recorder.record(config: config, request: request)
            return Translation(lemma: "", translation: "", partOfSpeech: "", note: "")
        }
    )

    await #expect(throws: TranslationError.InvalidConfiguration("LUPKA_OPENAI_AUTH must be keychain or none")) {
        try await service.translate(
            TranslationRequest(word: "word", context: "context", source: "English", target: "Russian")
        )
    }

    #expect(keyReads.values.isEmpty)
    #expect(recorder.config == nil)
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
