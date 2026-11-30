import Foundation

enum OCRLookupError: LocalizedError {
    case noWordUnderPointer

    var errorDescription: String? {
        "No word was found under the pointer. Move the pointer over a word and try again."
    }
}

@MainActor
final class OCRLookupFlow: LookupFlow {
    private let recognizer: any TextRecognizing
    private let selector: HoverWordSelector
    private let recognitionLanguages: [String]
    private let onResult: (WordSelection) -> Void

    init(
        recognitionLanguages: [String],
        recognizer: any TextRecognizing = VisionTextRecognizer(),
        selector: HoverWordSelector = HoverWordSelector(),
        onResult: @escaping (WordSelection) -> Void
    ) {
        self.recognitionLanguages = recognitionLanguages
        self.recognizer = recognizer
        self.selector = selector
        self.onResult = onResult
    }

    func lookup(_ capture: LookupCapture) async throws {
        let words = try await recognizer.recognizeText(
            in: capture.displays,
            recognitionLanguages: recognitionLanguages
        )
        guard let selection = selector.select(words: words, in: capture) else {
            throw OCRLookupError.noWordUnderPointer
        }
        onResult(selection)
    }
}
