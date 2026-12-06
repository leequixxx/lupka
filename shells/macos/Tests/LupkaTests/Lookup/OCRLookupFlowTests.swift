import CoreGraphics
import Foundation
import LupkaCore
import Testing

@testable import Lupka

private enum StubOCRError: LocalizedError {
    case failed

    var errorDescription: String? {
        "Synthetic OCR failure"
    }
}

private actor StubTextRecognizer: TextRecognizing {
    private var results: [Result<[RecognizedWord], StubOCRError>]
    private(set) var receivedLanguages: [[String]] = []
    private(set) var receivedDisplayIDs: [[CGDirectDisplayID]] = []
    private(set) var receivedRegions: [TextRecognitionRegion?] = []

    init(results: [Result<[RecognizedWord], StubOCRError>]) {
        precondition(!results.isEmpty)
        self.results = results
    }

    func recognizeText(
        in displays: [CapturedDisplayFrame],
        recognitionLanguages: [String],
        region: TextRecognitionRegion?
    ) async throws -> [RecognizedWord] {
        receivedLanguages.append(recognitionLanguages)
        receivedDisplayIDs.append(displays.map(\.displayID))
        receivedRegions.append(region)
        let result = results.count > 1 ? results.removeFirst() : results[0]
        return try result.get()
    }
}

private enum StubTranslationError: LocalizedError {
    case failed

    var errorDescription: String? {
        "Synthetic translation failure"
    }
}

@MainActor
private final class StubTranslator: Translating {
    private var results: [Result<Translation, Error>]
    private(set) var requests: [TranslationRequest] = []
    private(set) var keychainInteraction: [Bool] = []

    init(results: [Result<Translation, Error>]) {
        precondition(!results.isEmpty)
        self.results = results
    }

    func translate(
        _ request: TranslationRequest,
        allowingKeychainInteraction: Bool
    ) async throws -> Translation {
        requests.append(request)
        keychainInteraction.append(allowingKeychainInteraction)
        let result = results.count > 1 ? results.removeFirst() : results[0]
        return try result.get()
    }
}

@Test @MainActor
func hotKeyRunsOCRWithProfileLanguagesAndReturnsStructuredSelection() async throws {
    let words = makeOCRWords()
    let recognizer = StubTextRecognizer(results: [.success(words)])
    var selections: [WordSelection] = []
    var resultPointers: [CGPoint] = []
    let flow = OCRLookupFlow(
        recognitionLanguages: ["en-US", "pl-PL"],
        translator: StubTranslator(results: [.success(makeOCRTranslation())]),
        recognizer: recognizer,
        onResult: { selection, capture in
            selections.append(selection)
            resultPointers.append(capture.pointer)
        }
    )
    let coordinator = try makeOCRCoordinator(
        flow: flow,
        onError: { Issue.record("Unexpected lookup error: \($0)") }
    )

    await coordinator.handleHotKey()

    #expect(selections == [
        WordSelection(target: words[1], sourceLine: "left target right")
    ])
    #expect(resultPointers == [CGPoint(x: 35, y: 25)])
    let languages = await recognizer.receivedLanguages
    let displayIDs = await recognizer.receivedDisplayIDs
    let regions = await recognizer.receivedRegions
    #expect(languages == [["en-US", "pl-PL"]])
    #expect(displayIDs == [[7]])
    #expect(regions.count == 1)
    #expect(regions[0]?.displayID == 7)
    #expect(regions[0]?.desktopRect == CGRect(x: 0, y: 0, width: 100, height: 100))
}

@Test @MainActor
func noWordErrorUsesCoordinatorErrorPathAndNextLookupRecovers() async throws {
    let words = makeOCRWords()
    let recognizer = StubTextRecognizer(results: [.success([]), .success(words)])
    var selections: [WordSelection] = []
    var errors: [String] = []
    var successfulCaptures = 0
    let flow = OCRLookupFlow(
        recognitionLanguages: ["en-US"],
        translator: StubTranslator(results: [.success(makeOCRTranslation())]),
        recognizer: recognizer,
        onResult: { selection, _ in selections.append(selection) }
    )
    let coordinator = try makeOCRCoordinator(
        flow: flow,
        onCaptureSucceeded: { successfulCaptures += 1 },
        onError: { errors.append($0.localizedDescription) }
    )

    await coordinator.handleHotKey()
    #expect(successfulCaptures == 1)
    #expect(selections.isEmpty)
    await coordinator.handleHotKey()

    #expect(errors == [OCRLookupError.noWordUnderPointer.localizedDescription])
    #expect(selections.map(\.target) == [words[1]])
}

@Test @MainActor
func ocrFailureUsesCoordinatorErrorPathAndNextLookupRecovers() async throws {
    let words = makeOCRWords()
    let recognizer = StubTextRecognizer(results: [.failure(.failed), .success(words)])
    var selections: [WordSelection] = []
    var errors: [String] = []
    let flow = OCRLookupFlow(
        recognitionLanguages: ["en-US"],
        translator: StubTranslator(results: [.success(makeOCRTranslation())]),
        recognizer: recognizer,
        onResult: { selection, _ in selections.append(selection) }
    )
    let coordinator = try makeOCRCoordinator(flow: flow, onError: { errors.append($0.localizedDescription) })

    await coordinator.handleHotKey()
    await coordinator.handleHotKey()

    #expect(errors == ["Synthetic OCR failure"])
    #expect(selections.map(\.target) == [words[1]])
}

@Test @MainActor
func missingTranslationProviderReportsAnErrorAfterShowingTheSelection() async throws {
    let words = makeOCRWords()
    var selections: [WordSelection] = []
    var errors: [String] = []
    let flow = OCRLookupFlow(
        recognitionLanguages: ["en-US"],
        translator: UnavailableTranslationService(),
        recognizer: StubTextRecognizer(results: [.success(words)]),
        onResult: { selection, _ in selections.append(selection) }
    )
    let coordinator = try makeOCRCoordinator(flow: flow, onError: { errors.append($0.localizedDescription) })

    await coordinator.handleHotKey()

    #expect(selections.map(\.target) == [words[1]])
    #expect(errors == [OCRLookupError.translationUnavailable.localizedDescription])
}

@Test @MainActor
func renewedKeychainConsentKeepsOCRResultAndWaitsForExplicitAuthorization() async throws {
    let words = makeOCRWords()
    let expected = makeOCRTranslation()
    let translator = StubTranslator(results: [
        .failure(KeychainAPIKeyError.authorizationRequired),
        .success(expected),
    ])
    var selections: [WordSelection] = []
    var authorizationHandler: OCRLookupFlow.AuthorizationHandler?
    let flow = OCRLookupFlow(
        recognitionLanguages: ["en-US"],
        translator: translator,
        recognizer: StubTextRecognizer(results: [.success(words)]),
        onAuthorizationRequired: { authorizationHandler = $0 },
        onResult: { selection, _ in selections.append(selection) }
    )
    let coordinator = try makeOCRCoordinator(
        flow: flow,
        onError: { Issue.record("Unexpected lookup error: \($0)") }
    )

    await coordinator.handleHotKey()

    #expect(selections.map(\.target) == [words[1]])
    #expect(translator.keychainInteraction == [false])
    #expect(authorizationHandler != nil)

    let translation = try await authorizationHandler?()

    #expect(translation == expected)
    #expect(translator.keychainInteraction == [false, true])
}

@Test @MainActor
func selectionArrivesBeforeTranslationAndTranslationReceivesThePromptInput() async throws {
    let words = makeOCRWords()
    let expected = Translation(
        lemma: "target",
        translation: "цель",
        partOfSpeech: "noun",
        note: ""
    )
    let translator = StubTranslator(results: [.success(expected)])
    var events: [String] = []
    let flow = OCRLookupFlow(
        recognitionLanguages: ["en-US"],
        sourceLanguage: "English",
        targetLanguage: "Russian",
        translator: translator,
        recognizer: StubTextRecognizer(results: [.success(words)]),
        onTranslation: { translation in
            #expect(translation == expected)
            events.append("translation")
        },
        onResult: { selection, _ in
            #expect(selection.target == words[1])
            events.append("selection")
        }
    )
    let coordinator = try makeOCRCoordinator(
        flow: flow,
        onError: { Issue.record("Unexpected lookup error: \($0)") }
    )

    await coordinator.handleHotKey()

    #expect(events == ["selection", "translation"])
    #expect(translator.requests == [
        TranslationRequest(
            word: "target",
            context: "left target right",
            source: "English",
            target: "Russian"
        )
    ])
}

@Test @MainActor
func translationFailureKeepsTheSelectionAndNextLookupRecovers() async throws {
    let words = makeOCRWords()
    let expected = Translation(lemma: "target", translation: "цель", partOfSpeech: "noun", note: "")
    let translator = StubTranslator(results: [.failure(StubTranslationError.failed), .success(expected)])
    let recognizer = StubTextRecognizer(results: [.success(words)])
    var selections: [WordSelection] = []
    var translations: [Translation] = []
    var errors: [String] = []
    let flow = OCRLookupFlow(
        recognitionLanguages: ["en-US"],
        sourceLanguage: "English",
        targetLanguage: "Russian",
        translator: translator,
        recognizer: recognizer,
        onTranslation: { translations.append($0) },
        onResult: { selection, _ in selections.append(selection) }
    )
    let coordinator = try makeOCRCoordinator(flow: flow, onError: { errors.append($0.localizedDescription) })

    await coordinator.handleHotKey()
    await coordinator.handleHotKey()

    #expect(selections.map(\.target) == [words[1], words[1]])
    #expect(translations == [expected])
    #expect(errors == ["Synthetic translation failure"])
}

@MainActor
private func makeOCRCoordinator(
    flow: OCRLookupFlow,
    onCaptureSucceeded: @escaping () -> Void = {},
    onError: @escaping (Error) -> Void
) throws -> LookupCoordinator {
    LookupCoordinator(
        capturer: StubCapturer(result: .success([try makeOCRDisplay()])),
        pointerLocator: StubPointerLocator(displayID: 7, position: CGPoint(x: 35, y: 25)),
        lookupFlow: flow,
        onCaptureSucceeded: onCaptureSucceeded,
        onError: onError
    )
}

private func makeOCRDisplay() throws -> CapturedDisplayFrame {
    CapturedDisplayFrame(
        image: try makeImage(width: 100, height: 100),
        displayID: 7,
        displayFrame: CGRect(x: 0, y: 0, width: 100, height: 100)
    )
}

private func makeOCRTranslation() -> Translation {
    Translation(lemma: "target", translation: "цель", partOfSpeech: "noun", note: "")
}

private func makeOCRWords() -> [RecognizedWord] {
    [
        RecognizedWord(
            text: "left",
            boundingBox: CGRect(x: 0, y: 20, width: 15, height: 10),
            displayID: 7
        ),
        RecognizedWord(
            text: "target",
            boundingBox: CGRect(x: 20, y: 20, width: 30, height: 10),
            displayID: 7
        ),
        RecognizedWord(
            text: "right",
            boundingBox: CGRect(x: 60, y: 20, width: 20, height: 10),
            displayID: 7
        ),
    ]
}
