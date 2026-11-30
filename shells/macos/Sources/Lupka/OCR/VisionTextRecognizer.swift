import CoreGraphics
import Foundation

enum VisionOCRError: LocalizedError {
    case noRecognitionLanguages
    case unsupportedRecognitionLanguages([String])
    case languageSupportCheckFailed(underlying: any Error)
    case recognitionFailed(displayID: CGDirectDisplayID, underlying: any Error)

    var errorDescription: String? {
        switch self {
        case .noRecognitionLanguages:
            "Select at least one OCR language in the active language profile."
        case let .unsupportedRecognitionLanguages(languages):
            "Apple Vision does not support these OCR languages: \(languages.joined(separator: ", ")). Update the active language profile."
        case let .languageSupportCheckFailed(underlying):
            "Lupka could not check Apple Vision language support: \(underlying.localizedDescription)"
        case let .recognitionFailed(displayID, underlying):
            "Apple Vision could not recognize text on display \(displayID): \(underlying.localizedDescription)"
        }
    }
}

struct VisionTextRecognizer: TextRecognizing {
    private let performer: any VisionRequestPerforming
    private let warmupTask: Task<Void, Never>?

    init(
        performer: any VisionRequestPerforming = SystemVisionRequestPerformer(),
        warmupTask: Task<Void, Never>? = nil
    ) {
        self.performer = performer
        self.warmupTask = warmupTask
    }

    func recognizeText(
        in displays: [CapturedDisplayFrame],
        recognitionLanguages: [String]
    ) async throws -> [RecognizedWord] {
        guard !recognitionLanguages.isEmpty else {
            throw VisionOCRError.noRecognitionLanguages
        }
        await warmupTask?.value

        let supportedLanguages: [String]
        let languageSupportStopwatch = LookupStopwatch()
        do {
            supportedLanguages = try performer.supportedRecognitionLanguages()
        } catch {
            throw VisionOCRError.languageSupportCheckFailed(underlying: error)
        }
        writeToConsole(
            "Vision language support loaded in \(languageSupportStopwatch.elapsedMilliseconds) ms."
        )
        let supportedLanguageSet = Set(supportedLanguages)
        let unsupportedLanguages = recognitionLanguages.filter { !supportedLanguageSet.contains($0) }
        guard unsupportedLanguages.isEmpty else {
            throw VisionOCRError.unsupportedRecognitionLanguages(unsupportedLanguages)
        }

        var recognizedWords: [RecognizedWord] = []
        for (index, display) in displays.enumerated() {
            let displayStopwatch = LookupStopwatch()
            let observations: [VisionWordObservation]
            do {
                observations = try performer.perform(
                    on: display.image,
                    recognitionLanguages: recognitionLanguages
                )
            } catch {
                throw VisionOCRError.recognitionFailed(displayID: display.displayID, underlying: error)
            }

            let converter = DisplayCoordinateConverter(
                displayFrame: display.displayFrame,
                imageSize: CGSize(
                    width: CGFloat(display.image.width),
                    height: CGFloat(display.image.height)
                )
            )
            recognizedWords.append(
                contentsOf: observations.map { observation in
                    RecognizedWord(
                        text: observation.text,
                        boundingBox: converter.imageRect(
                            fromVisionNormalizedRect: observation.normalizedBoundingBox
                        ),
                        displayID: display.displayID
                    )
                }
            )
            writeToConsole(
                "Vision OCR display \(index + 1)/\(displays.count) completed in \(displayStopwatch.elapsedMilliseconds) ms."
            )
        }
        return recognizedWords
    }
}
