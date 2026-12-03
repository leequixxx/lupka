import Foundation
import LupkaCore

enum OCRLookupError: LocalizedError {
    case noWordUnderPointer
    case translationUnavailable

    var errorDescription: String? {
        switch self {
        case .noWordUnderPointer:
            "No word was found under the pointer. Move the pointer over a word and try again."
        case .translationUnavailable:
            "Translation is not configured. Set the OpenAI-compatible provider settings and try again."
        }
    }
}

@MainActor
final class OCRLookupFlow: LookupFlow {
    private let recognizer: any TextRecognizing
    private let selector: HoverWordSelector
    private let recognitionLanguages: [String]
    private let sourceLanguage: String
    private let targetLanguage: String
    private let translator: (any Translating)?
    private let onTranslation: (Translation) -> Void
    private let onResult: (WordSelection, LookupCapture) -> Void
    private let recognitionRegionSize = CGSize(width: 1_200, height: 160)

    init(
        recognitionLanguages: [String],
        sourceLanguage: String = "",
        targetLanguage: String = "",
        translator: (any Translating)? = nil,
        recognizer: (any TextRecognizing)? = nil,
        selector: HoverWordSelector = HoverWordSelector(),
        onTranslation: @escaping (Translation) -> Void = { _ in },
        onResult: @escaping (WordSelection, LookupCapture) -> Void
    ) {
        self.recognitionLanguages = recognitionLanguages
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.translator = translator
        self.recognizer = recognizer ?? VisionTextRecognizer.warmingUp(
            recognitionLanguages: recognitionLanguages
        )
        self.selector = selector
        self.onTranslation = onTranslation
        self.onResult = onResult
    }

    func lookup(_ capture: LookupCapture, onOCRPopupPresented: () -> Void) async throws {
        guard let region = capture.textRecognitionRegion(aroundPointerWithSize: recognitionRegionSize) else {
            throw OCRLookupError.noWordUnderPointer
        }
        let words = try await recognizer.recognizeText(
            in: capture.displays,
            recognitionLanguages: recognitionLanguages,
            region: region
        )
        guard let selection = selector.select(words: words, in: capture) else {
            throw OCRLookupError.noWordUnderPointer
        }
        onResult(selection, capture)
        onOCRPopupPresented()
        guard let translator else {
            return
        }
        let translation = try await translator.translate(
            TranslationRequest(
                word: selection.target.text,
                context: selection.sourceLine,
                source: sourceLanguage,
                target: targetLanguage
            )
        )
        onTranslation(translation)
    }
}
