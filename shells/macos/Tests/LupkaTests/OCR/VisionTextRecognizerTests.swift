import CoreGraphics
import Foundation
import Testing

@testable import Lupka

private enum StubVisionError: Error, Equatable {
    case unexpectedLanguages([String])
    case unexpectedRegionOfInterest(CGRect)
    case supportFailed
    case recognitionFailed
}

private struct StubVisionRequestPerformer: VisionRequestPerforming {
    var supportedLanguages: [String] = ["en-US", "pl-PL"]
    var expectedLanguages: [String] = ["en-US"]
    var observationsByImageWidth: [Int: [VisionWordObservation]] = [:]
    var expectedRegionOfInterest: CGRect?
    var supportError: StubVisionError?
    var recognitionError: StubVisionError?

    func supportedRecognitionLanguages() throws -> [String] {
        if let supportError {
            throw supportError
        }
        return supportedLanguages
    }

    func perform(
        on image: CGImage,
        recognitionLanguages: [String],
        regionOfInterest: CGRect
    ) throws -> [VisionWordObservation] {
        guard recognitionLanguages == expectedLanguages else {
            throw StubVisionError.unexpectedLanguages(recognitionLanguages)
        }
        if let expectedRegionOfInterest, regionOfInterest != expectedRegionOfInterest {
            throw StubVisionError.unexpectedRegionOfInterest(regionOfInterest)
        }
        if let recognitionError {
            throw recognitionError
        }
        return observationsByImageWidth[image.width] ?? []
    }
}

@Test
func recognizerProcessesEveryDisplayAndMapsWordsToLocalPixels() async throws {
    let performer = StubVisionRequestPerformer(
        observationsByImageWidth: [
            100: [
                VisionWordObservation(
                    text: "hello",
                    normalizedBoundingBox: CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25)
                )
            ],
            200: [
                VisionWordObservation(
                    text: "world",
                    normalizedBoundingBox: CGRect(x: 0.125, y: 0.25, width: 0.25, height: 0.125)
                )
            ],
        ]
    )
    let displays = [
        CapturedDisplayFrame(
            image: try makeImage(width: 100, height: 100),
            displayID: 7,
            displayFrame: CGRect(x: -50, y: -50, width: 50, height: 50)
        ),
        CapturedDisplayFrame(
            image: try makeImage(width: 200, height: 100),
            displayID: 8,
            displayFrame: CGRect(x: 200, y: 100, width: 200, height: 100)
        ),
    ]

    let words = try await VisionTextRecognizer(performer: performer).recognizeText(
        in: displays,
        recognitionLanguages: ["en-US"]
    )

    #expect(words == [
        RecognizedWord(
            text: "hello",
            boundingBox: CGRect(x: 25, y: 25, width: 50, height: 25),
            displayID: 7
        ),
        RecognizedWord(
            text: "world",
            boundingBox: CGRect(x: 25, y: 62.5, width: 50, height: 12.5),
            displayID: 8
        ),
    ])
}

@Test
func recognizerRestrictsOCRToThePointerDisplayAndRegion() async throws {
    let performer = StubVisionRequestPerformer(
        observationsByImageWidth: [
            100: [
                VisionWordObservation(
                    text: "hello",
                    normalizedBoundingBox: CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25)
                )
            ]
        ],
        expectedRegionOfInterest: CGRect(x: 0.1, y: 0.6, width: 0.4, height: 0.2)
    )
    let displays = [
        CapturedDisplayFrame(
            image: try makeImage(width: 100, height: 100),
            displayID: 7,
            displayFrame: CGRect(x: 0, y: 0, width: 100, height: 100)
        ),
        CapturedDisplayFrame(
            image: try makeImage(width: 200, height: 100),
            displayID: 8,
            displayFrame: CGRect(x: 100, y: 0, width: 200, height: 100)
        ),
    ]

    let words = try await VisionTextRecognizer(performer: performer).recognizeText(
        in: displays,
        recognitionLanguages: ["en-US"],
        region: TextRecognitionRegion(
            displayID: 7,
            desktopRect: CGRect(x: 10, y: 20, width: 40, height: 20)
        )
    )

    #expect(words == [
        RecognizedWord(
            text: "hello",
            boundingBox: CGRect(x: 25, y: 25, width: 50, height: 25),
            displayID: 7
        )
    ])
}

@Test
func recognizerRejectsEmptyRecognitionLanguages() async {
    do {
        _ = try await VisionTextRecognizer(performer: StubVisionRequestPerformer()).recognizeText(
            in: [],
            recognitionLanguages: []
        )
        Issue.record("Expected an empty-language error")
    } catch VisionOCRError.noRecognitionLanguages {
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test
func recognizerReportsUnsupportedRecognitionLanguages() async {
    do {
        _ = try await VisionTextRecognizer(performer: StubVisionRequestPerformer()).recognizeText(
            in: [],
            recognitionLanguages: ["unsupported"]
        )
        Issue.record("Expected an unsupported-language error")
    } catch let VisionOCRError.unsupportedRecognitionLanguages(languages) {
        #expect(languages == ["unsupported"])
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test
func recognizerSurfacesLanguageSupportFailures() async {
    let performer = StubVisionRequestPerformer(supportError: .supportFailed)

    do {
        _ = try await VisionTextRecognizer(performer: performer).recognizeText(
            in: [],
            recognitionLanguages: ["en-US"]
        )
        Issue.record("Expected a language-support error")
    } catch let VisionOCRError.languageSupportCheckFailed(underlying) {
        #expect(underlying as? StubVisionError == .supportFailed)
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test
func recognizerAddsDisplayContextToRecognitionFailures() async throws {
    let performer = StubVisionRequestPerformer(recognitionError: .recognitionFailed)
    let display = CapturedDisplayFrame(
        image: try makeImage(width: 100, height: 100),
        displayID: 42,
        displayFrame: CGRect(x: 0, y: 0, width: 100, height: 100)
    )

    do {
        _ = try await VisionTextRecognizer(performer: performer).recognizeText(
            in: [display],
            recognitionLanguages: ["en-US"]
        )
        Issue.record("Expected a recognition error")
    } catch let VisionOCRError.recognitionFailed(displayID, underlying) {
        #expect(displayID == 42)
        #expect(underlying as? StubVisionError == .recognitionFailed)
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}
