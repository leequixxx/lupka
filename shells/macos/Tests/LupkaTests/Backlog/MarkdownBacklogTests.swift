import CoreGraphics
import Foundation
import ImageIO
import LupkaCore
import Testing

@testable import Lupka

private enum StubBacklogError: LocalizedError {
    case failed

    var errorDescription: String? {
        "Synthetic backlog failure"
    }
}

@Test @MainActor
func markdownBacklogSavesCroppedImageBeforeAppendingAndDeduplicates() throws {
    let directory = try makeBacklogTestDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let backlogURL = directory.appendingPathComponent("nested/Backlog.md")
    let imagesURL = directory.appendingPathComponent("Images")
    let backlog = MarkdownBacklog(
        backlogURL: backlogURL,
        imagesDirectoryURL: imagesURL,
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

    let imageURL = URL(fileURLWithPath: try imagePathForLemma(
        imagesDir: imagesURL.path,
        lemma: translation.lemma
    ))
    let contents = try String(contentsOf: backlogURL, encoding: .utf8)
    #expect(contents == "Target :: цель 📷 [image](../Images/\(imageURL.lastPathComponent))\n")
    #expect(try backlog.contains(lemma: "target"))
    #expect(FileManager.default.fileExists(atPath: imageURL.path))
    let source = try #require(CGImageSourceCreateWithURL(imageURL as CFURL, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    #expect(image.width == 260)
    #expect(image.height == 260)

    #expect(try backlog.save(capture: capture, selection: selection, translation: translation) == .alreadySaved)
    #expect(try String(contentsOf: backlogURL, encoding: .utf8) == contents)
}

@Test @MainActor
func markdownBacklogReportsInvalidUTF8InTheChosenLanguage() throws {
    let directory = try makeBacklogTestDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let backlogURL = directory.appendingPathComponent("Backlog.md")
    try Data([0xFF, 0x0A]).write(to: backlogURL)
    let backlog = MarkdownBacklog(backlogURL: backlogURL, imagesDirectoryURL: directory)

    do {
        _ = try backlog.contains(lemma: "target")
        Issue.record("Expected an encoding error for the Markdown backlog.")
    } catch SinkError.InvalidEncoding(let path) {
        #expect(path == backlogURL.path)
        let error = SinkError.InvalidEncoding(path: path)
        #expect(L10n.message(for: error, language: "pl").contains("nieprawidłowym kodowaniu UTF-8"))
    }
}

@Test @MainActor
func markdownBacklogLocalizesAFileBlockingTheImageDirectory() throws {
    let directory = try makeBacklogTestDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let backlogURL = directory.appendingPathComponent("Backlog.md")
    let imagesURL = directory.appendingPathComponent("Images")
    try Data().write(to: imagesURL)
    let backlog = MarkdownBacklog(backlogURL: backlogURL, imagesDirectoryURL: imagesURL)
    let capture = try makeBacklogCapture()
    let selection = WordSelection(
        target: RecognizedWord(text: "target", boundingBox: CGRect(x: 20, y: 20, width: 30, height: 10), displayID: 7),
        sourceLine: "target"
    )
    let translation = Translation(lemma: "target", translation: "cel", partOfSpeech: "noun", note: "")

    do {
        _ = try backlog.save(capture: capture, selection: selection, translation: translation)
        Issue.record("Expected image saving to fail when the folder path is a file.")
    } catch let error as BacklogImageFileError {
        #expect(error.path == imagesURL.path)
        #expect(L10n.message(for: error, language: "pl").contains("w tym miejscu istnieje już plik lub folder"))
    }
    #expect(!FileManager.default.fileExists(atPath: backlogURL.path))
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

@Test @MainActor
func markdownBacklogLinksDistinctHashedImagesForSanitizationCollisions() throws {
    let directory = try makeBacklogTestDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let backlogURL = directory.appendingPathComponent("Backlog.md")
    let imagesURL = directory.appendingPathComponent("Images")
    let backlog = MarkdownBacklog(backlogURL: backlogURL, imagesDirectoryURL: imagesURL)
    let capture = try makeBacklogCapture()
    let selection = WordSelection(
        target: RecognizedWord(
            text: "word",
            boundingBox: CGRect(x: 20, y: 20, width: 30, height: 10),
            displayID: 7
        ),
        sourceLine: "word"
    )

    #expect(try backlog.save(
        capture: capture,
        selection: selection,
        translation: Translation(lemma: "foo/bar", translation: "first", partOfSpeech: "noun", note: "")
    ) == .saved)
    #expect(try backlog.save(
        capture: capture,
        selection: selection,
        translation: Translation(lemma: "foo bar", translation: "second", partOfSpeech: "noun", note: "")
    ) == .saved)

    let firstFilename = URL(fileURLWithPath: try imagePathForLemma(
        imagesDir: imagesURL.path,
        lemma: "foo/bar"
    )).lastPathComponent
    let secondFilename = URL(fileURLWithPath: try imagePathForLemma(
        imagesDir: imagesURL.path,
        lemma: "foo bar"
    )).lastPathComponent
    let filenames = try FileManager.default.contentsOfDirectory(atPath: imagesURL.path)
    #expect(Set(filenames) == Set([firstFilename, secondFilename]))
    #expect(firstFilename != secondFilename)
    #expect(try String(contentsOf: backlogURL, encoding: .utf8) == "foo/bar :: first 📷 [image](Images/\(firstFilename))\nfoo bar :: second 📷 [image](Images/\(secondFilename))\n")
}

@Test @MainActor
func markdownBacklogUsesCapturedSourceAppAndRemovesNewImageAfterSinkFailure() throws {
    let directory = try makeBacklogTestDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let backlogURL = directory.appendingPathComponent("Backlog.md")
    let imagesURL = directory.appendingPathComponent("Images")
    var attemptedEntry: LookupEntry?
    let backlog = MarkdownBacklog(
        backlogURL: backlogURL,
        imagesDirectoryURL: imagesURL,
        addEntry: { _, entry in
            attemptedEntry = entry
            throw StubBacklogError.failed
        }
    )
    let originalCapture = try makeBacklogCapture()
    let capture = LookupCapture(
        displays: originalCapture.displays,
        pointer: originalCapture.pointer,
        pointerDisplayID: originalCapture.pointerDisplayID,
        sourceApp: "Original Game"
    )
    let selection = WordSelection(
        target: RecognizedWord(
            text: "target",
            boundingBox: CGRect(x: 20, y: 20, width: 30, height: 10),
            displayID: 7
        ),
        sourceLine: "left target right"
    )

    #expect(throws: StubBacklogError.self) {
        try backlog.save(
            capture: capture,
            selection: selection,
            translation: Translation(lemma: "target", translation: "цель", partOfSpeech: "noun", note: "")
        )
    }
    #expect(attemptedEntry?.sourceApp == "Original Game")
    #expect(!FileManager.default.fileExists(atPath: backlogURL.path))
    #expect(try FileManager.default.contentsOfDirectory(atPath: imagesURL.path).isEmpty)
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
