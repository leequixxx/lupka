import CoreGraphics
import Foundation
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

    init(results: [Result<[RecognizedWord], StubOCRError>]) {
        precondition(!results.isEmpty)
        self.results = results
    }

    func recognizeText(
        in displays: [CapturedDisplayFrame],
        recognitionLanguages: [String]
    ) async throws -> [RecognizedWord] {
        receivedLanguages.append(recognitionLanguages)
        receivedDisplayIDs.append(displays.map(\.displayID))
        let result = results.count > 1 ? results.removeFirst() : results[0]
        return try result.get()
    }
}

@Test @MainActor
func hotKeyRunsOCRWithProfileLanguagesAndReturnsStructuredSelection() async throws {
    let words = makeOCRWords()
    let recognizer = StubTextRecognizer(results: [.success(words)])
    var selections: [WordSelection] = []
    let flow = OCRLookupFlow(
        recognitionLanguages: ["en-US", "pl-PL"],
        recognizer: recognizer,
        onResult: { selections.append($0) }
    )
    let coordinator = try makeOCRCoordinator(
        flow: flow,
        onError: { Issue.record("Unexpected lookup error: \($0)") }
    )

    await coordinator.handleHotKey()

    #expect(selections == [
        WordSelection(target: words[1], sourceLine: "left target right")
    ])
    let languages = await recognizer.receivedLanguages
    let displayIDs = await recognizer.receivedDisplayIDs
    #expect(languages == [["en-US", "pl-PL"]])
    #expect(displayIDs == [[7]])
}

@Test @MainActor
func noWordErrorUsesCoordinatorErrorPathAndNextLookupRecovers() async throws {
    let words = makeOCRWords()
    let recognizer = StubTextRecognizer(results: [.success([]), .success(words)])
    var selections: [WordSelection] = []
    var errors: [String] = []
    let flow = OCRLookupFlow(
        recognitionLanguages: ["en-US"],
        recognizer: recognizer,
        onResult: { selections.append($0) }
    )
    let coordinator = try makeOCRCoordinator(flow: flow, onError: { errors.append($0.localizedDescription) })

    await coordinator.handleHotKey()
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
        recognizer: recognizer,
        onResult: { selections.append($0) }
    )
    let coordinator = try makeOCRCoordinator(flow: flow, onError: { errors.append($0.localizedDescription) })

    await coordinator.handleHotKey()
    await coordinator.handleHotKey()

    #expect(errors == ["Synthetic OCR failure"])
    #expect(selections.map(\.target) == [words[1]])
}

@MainActor
private func makeOCRCoordinator(
    flow: OCRLookupFlow,
    onError: @escaping (Error) -> Void
) throws -> LookupCoordinator {
    LookupCoordinator(
        capturer: StubCapturer(result: .success([try makeOCRDisplay()])),
        pointerLocator: StubPointerLocator(displayID: 7, position: CGPoint(x: 35, y: 25)),
        lookupFlow: flow,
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
