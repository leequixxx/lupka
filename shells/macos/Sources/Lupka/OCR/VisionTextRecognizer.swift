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
            L10n.text("Select at least one OCR language in the active language profile.")
        case let .unsupportedRecognitionLanguages(languages):
            L10n.format("Apple Vision does not support these OCR languages: %@. Update the active language profile.", languages.joined(separator: ", "))
        case let .languageSupportCheckFailed(underlying):
            L10n.format("Lupka could not check Apple Vision language support: %@", underlying.localizedDescription)
        case let .recognitionFailed(displayID, underlying):
            L10n.format("Apple Vision could not recognize text on display %1$@: %2$@", String(displayID), underlying.localizedDescription)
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
        recognitionLanguages: [String],
        region: TextRecognitionRegion?
    ) async throws -> [RecognizedWord] {
        guard !recognitionLanguages.isEmpty else {
            throw VisionOCRError.noRecognitionLanguages
        }
        await warmupTask?.value

        let supportedLanguages: [String]
        do {
            supportedLanguages = try performer.supportedRecognitionLanguages()
        } catch {
            throw VisionOCRError.languageSupportCheckFailed(underlying: error)
        }
        let supportedLanguageSet = Set(supportedLanguages)
        let unsupportedLanguages = recognitionLanguages.filter { !supportedLanguageSet.contains($0) }
        guard unsupportedLanguages.isEmpty else {
            throw VisionOCRError.unsupportedRecognitionLanguages(unsupportedLanguages)
        }

        var recognizedWords: [RecognizedWord] = []
        for display in displays where region == nil || display.displayID == region?.displayID {
            let converter = DisplayCoordinateConverter(
                displayFrame: display.displayFrame,
                imageSize: CGSize(
                    width: CGFloat(display.image.width),
                    height: CGFloat(display.image.height)
                )
            )
            let regionOfInterest = region.map {
                converter.visionRegionOfInterest(forDesktopRect: $0.desktopRect)
            } ?? CGRect(x: 0, y: 0, width: 1, height: 1)
            let observations: [VisionWordObservation]
            do {
                observations = try performer.perform(
                    on: display.image,
                    recognitionLanguages: recognitionLanguages,
                    regionOfInterest: regionOfInterest
                )
            } catch {
                throw VisionOCRError.recognitionFailed(displayID: display.displayID, underlying: error)
            }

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
        }
        return recognizedWords
    }
}
