import CoreGraphics

struct VisionWordObservation: Equatable, Sendable {
    let text: String
    let normalizedBoundingBox: CGRect
}

protocol VisionRequestPerforming: Sendable {
    func supportedRecognitionLanguages() throws -> [String]

    func perform(
        on image: CGImage,
        recognitionLanguages: [String],
        regionOfInterest: CGRect
    ) throws -> [VisionWordObservation]
}
