import CoreGraphics
import Foundation
import Testing
import Vision

@testable import Lupka

@Test
func visionRequestUsesAccurateRecognitionAndLanguageCorrection() {
    let request = SystemVisionRequestPerformer.makeRequest(
        recognitionLanguages: ["en-US", "pl-PL"]
    )

    #expect(request.recognitionLevel == .accurate)
    #expect(request.usesLanguageCorrection)
    #expect(request.recognitionLanguages == ["en-US", "pl-PL"])
}

@Test
func visionRequestAppliesRegionOfInterest() {
    let region = CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.3)

    let request = SystemVisionRequestPerformer.makeRequest(
        recognitionLanguages: ["en-US"],
        regionOfInterest: region
    )

    #expect(request.regionOfInterest == region)
}

@Test
func regionBoundingBoxesConvertBackToFullImageCoordinates() {
    let box = SystemVisionRequestPerformer.fullImageBoundingBox(
        CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5),
        in: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
    )

    #expect(box == CGRect(x: 0.625, y: 0.625, width: 0.25, height: 0.25))
}

@Test
func systemVisionReportsSupportedRecognitionLanguages() throws {
    let languages = try SystemVisionRequestPerformer().supportedRecognitionLanguages()

    #expect(!languages.isEmpty)
}

@Test
func recognizedWordsUseIndividualCandidateRanges() throws {
    let boxes = [
        NSRange(location: 0, length: 5): CGRect(x: 0.05, y: 0.5, width: 0.2, height: 0.1),
        NSRange(location: 6, length: 5): CGRect(x: 0.3, y: 0.5, width: 0.2, height: 0.1),
        NSRange(location: 12, length: 5): CGRect(x: 0.55, y: 0.5, width: 0.2, height: 0.1),
    ]

    let words = try SystemVisionRequestPerformer.recognizedWords(in: "Hello brave world") {
        boxes[$0]
    }

    #expect(words.map(\.text) == ["Hello", "brave", "world"])
    #expect(words.map(\.normalizedBoundingBox) == [
        boxes[NSRange(location: 0, length: 5)],
        boxes[NSRange(location: 6, length: 5)],
        boxes[NSRange(location: 12, length: 5)],
    ])
}

@Test
func recognizedWordsSkipRangesWithoutBoundingBoxes() throws {
    let helloBox = CGRect(x: 0.05, y: 0.5, width: 0.2, height: 0.1)

    let words = try SystemVisionRequestPerformer.recognizedWords(in: "Hello world") { range in
        range.location == 0 ? helloBox : nil
    }

    #expect(words == [VisionWordObservation(text: "Hello", normalizedBoundingBox: helloBox)])
}
