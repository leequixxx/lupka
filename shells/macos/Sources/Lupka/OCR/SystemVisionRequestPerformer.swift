import Foundation
import Vision

struct SystemVisionRequestPerformer: VisionRequestPerforming {
    private static let revision = VNRecognizeTextRequestRevision3

    func supportedRecognitionLanguages() throws -> [String] {
        try Self.makeRequest(recognitionLanguages: []).supportedRecognitionLanguages()
    }

    func perform(
        on image: CGImage,
        recognitionLanguages: [String],
        regionOfInterest: CGRect
    ) throws -> [VisionWordObservation] {
        let request = Self.makeRequest(
            recognitionLanguages: recognitionLanguages,
            regionOfInterest: regionOfInterest
        )
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])

        guard let observations = request.results else {
            return []
        }
        let words = try observations.flatMap { observation -> [VisionWordObservation] in
            guard let candidate = observation.topCandidates(1).first else {
                return []
            }
            return try Self.recognizedWords(in: candidate.string) { range in
                guard let stringRange = Range(range, in: candidate.string) else {
                    return nil
                }
                return try candidate.boundingBox(for: stringRange)?.boundingBox
            }
        }
        return words.map { word in
            VisionWordObservation(
                text: word.text,
                normalizedBoundingBox: Self.fullImageBoundingBox(
                    word.normalizedBoundingBox,
                    in: regionOfInterest
                )
            )
        }
    }

    static func fullImageBoundingBox(_ rect: CGRect, in regionOfInterest: CGRect) -> CGRect {
        CGRect(
            x: regionOfInterest.minX + rect.minX * regionOfInterest.width,
            y: regionOfInterest.minY + rect.minY * regionOfInterest.height,
            width: rect.width * regionOfInterest.width,
            height: rect.height * regionOfInterest.height
        )
    }

    static func makeRequest(
        recognitionLanguages: [String],
        regionOfInterest: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    ) -> VNRecognizeTextRequest {
        let request = VNRecognizeTextRequest()
        request.revision = Self.revision
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = recognitionLanguages
        request.regionOfInterest = regionOfInterest
        return request
    }

    static func recognizedWords(
        in text: String,
        boundingBox: (NSRange) throws -> CGRect?
    ) throws -> [VisionWordObservation] {
        var wordRanges: [Range<String.Index>] = []
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: .byWords) {
            _, range, _, _ in
            wordRanges.append(range)
        }
        return try wordRanges.compactMap { range in
            guard let box = try boundingBox(NSRange(range, in: text)) else {
                return nil
            }
            return VisionWordObservation(
                text: String(text[range]),
                normalizedBoundingBox: box
            )
        }
    }
}
