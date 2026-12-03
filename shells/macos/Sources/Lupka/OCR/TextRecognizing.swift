import CoreGraphics

struct RecognizedWord: Equatable, Sendable {
    let text: String
    let boundingBox: CGRect
    let displayID: CGDirectDisplayID
}

struct TextRecognitionRegion: Equatable, Sendable {
    let displayID: CGDirectDisplayID
    let desktopRect: CGRect
}

protocol TextRecognizing: Sendable {
    func recognizeText(
        in displays: [CapturedDisplayFrame],
        recognitionLanguages: [String],
        region: TextRecognitionRegion?
    ) async throws -> [RecognizedWord]
}

extension TextRecognizing {
    func recognizeText(
        in displays: [CapturedDisplayFrame],
        recognitionLanguages: [String]
    ) async throws -> [RecognizedWord] {
        try await recognizeText(in: displays, recognitionLanguages: recognitionLanguages, region: nil)
    }
}
