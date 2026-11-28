import CoreGraphics

struct RecognizedWord: Equatable, Sendable {
    let text: String
    let boundingBox: CGRect
    let displayID: CGDirectDisplayID
}

protocol TextRecognizing: Sendable {
    func recognizeText(
        in displays: [CapturedDisplayFrame],
        recognitionLanguages: [String]
    ) async throws -> [RecognizedWord]
}
