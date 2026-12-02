import CoreGraphics
import Foundation
import ImageIO
import LupkaCore
import Testing

@testable import Lupka

@Test @MainActor
func markdownBacklogSavesCroppedImageBeforeAppendingAndDeduplicates() throws {
    let directory = try makeBacklogTestDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let backlogURL = directory.appendingPathComponent("nested/Backlog.md")
    let imagesURL = directory.appendingPathComponent("Images")
    let backlog = MarkdownBacklog(
        backlogURL: backlogURL,
        imagesDirectoryURL: imagesURL,
        sourceApp: { "Test Game" },
        timestamp: { "2026-12-02T12:00:00Z" }
    )
    let capture = try makeBacklogCapture()
    let selection = WordSelection(
        target: RecognizedWord(
            text: "targets",
            boundingBox: CGRect(x: 20, y: 20, width: 30, height: 10),
            displayID: 7
        ),
        sourceLine: "left target right"
    )
    let translation = Translation(
        lemma: "Target",
        translation: "цель",
        partOfSpeech: "noun",
        note: "A result or objective."
    )

    #expect(try backlog.save(capture: capture, selection: selection, translation: translation) == .saved)

    let contents = try String(contentsOf: backlogURL, encoding: .utf8)
    #expect(contents == "Target :: цель 📷\n")
    #expect(try backlog.contains(lemma: "target"))
    let imageURL = imagesURL.appendingPathComponent("target.png")
    #expect(FileManager.default.fileExists(atPath: imageURL.path))
    let source = try #require(CGImageSourceCreateWithURL(imageURL as CFURL, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    #expect(image.width == 260)
    #expect(image.height == 260)

    #expect(try backlog.save(capture: capture, selection: selection, translation: translation) == .alreadySaved)
    #expect(try String(contentsOf: backlogURL, encoding: .utf8) == contents)
}

@Test @MainActor
func markdownBacklogDoesNotWriteAnEntryWhenTheOriginalFrameIsUnavailable() throws {
    let directory = try makeBacklogTestDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let backlogURL = directory.appendingPathComponent("Backlog.md")
    let backlog = MarkdownBacklog(
        backlogURL: backlogURL,
        imagesDirectoryURL: directory.appendingPathComponent("Images")
    )
    let originalCapture = try makeBacklogCapture()
    let capture = LookupCapture(
        displays: [
            CapturedDisplayFrame(
                image: originalCapture.displays[0].image,
                displayID: 8,
                displayFrame: originalCapture.displays[0].displayFrame
            ),
        ],
        pointer: originalCapture.pointer,
        pointerDisplayID: originalCapture.pointerDisplayID
    )
    let selection = WordSelection(
        target: RecognizedWord(
            text: "target",
            boundingBox: CGRect(x: 20, y: 20, width: 30, height: 10),
            displayID: 7
        ),
        sourceLine: "left target right"
    )

    #expect(throws: BacklogImageError.self) {
        try backlog.save(
            capture: capture,
            selection: selection,
            translation: Translation(lemma: "target", translation: "цель", partOfSpeech: "noun", note: "")
        )
    }
    #expect(!FileManager.default.fileExists(atPath: backlogURL.path))
}

private func makeBacklogCapture() throws -> LookupCapture {
    LookupCapture(
        displays: [
            CapturedDisplayFrame(
                image: try makeImage(width: 400, height: 300),
                displayID: 7,
                displayFrame: CGRect(x: 0, y: 0, width: 400, height: 300)
            ),
        ],
        pointer: CGPoint(x: 35, y: 25),
        pointerDisplayID: 7
    )
}

private func makeBacklogTestDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("lupka-backlog-test-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}
