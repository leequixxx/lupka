import Foundation
import LupkaCore
import Testing

@Test
func coreInfoComesFromRust() {
    let info = coreInfo()

    #expect(info.name == "Lupka")
    #expect(info.version == "0.1.0")
}

@Test
func openAIProviderErrorsCrossTheFFIBoundary() {
    #expect(throws: TranslationError.self) {
        try translateWithOpenai(
            config: OpenAiProviderConfig(
                baseUrl: "not a URL",
                apiKey: "ffi-test-key",
                model: "test-model",
                reasoningEffort: nil
            ),
            request: TranslationRequest(
                word: "word",
                context: "context",
                source: "English",
                target: "Russian"
            )
        )
    }
}


@Test
func markdownSinkAndCropGeometryCrossTheFFIBoundary() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("lupka-core-ffi-test-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }
    let backlogURL = directory.appendingPathComponent("Backlog.md")
    let entry = LookupEntry(
        lemma: "target",
        translation: "цель",
        partOfSpeech: "noun",
        note: "",
        context: "left target right",
        sourceApp: "Test Game",
        imagePath: "Images/target.png",
        timestamp: "2026-12-02T12:00:00Z"
    )

    #expect(try markdownSinkAdd(path: backlogURL.path, entry: entry) == .added)
    #expect(try markdownSinkContains(path: backlogURL.path, lemma: "TARGET"))
    #expect(try markdownSinkAdd(path: backlogURL.path, entry: entry) == .duplicate)
    #expect(try String(contentsOf: backlogURL, encoding: .utf8) == "target :: цель 📷 [image](Images/target.png)\n")

    let crop = try wordCropRect(
        word: ImageRect(x: 400, y: 300, width: 40, height: 20),
        frameWidth: 1_000,
        frameHeight: 800
    )
    #expect(crop == PixelRect(x: 290, y: 180, width: 260, height: 260))
    let imagePath = try imagePathForLemma(imagesDir: "Images", lemma: "Coffee / tea")
    #expect(imagePath.hasPrefix("Images/coffee-tea-"))
    #expect(imagePath.hasSuffix(".png"))
}


@Test
func structuredSinksCrossTheFFIBoundary() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("lupka-structured-sinks-ffi-test-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }
    let entry = LookupEntry(
        lemma: "Targeted",
        translation: "цель, \"точная\"\nвторая строка",
        partOfSpeech: "noun, verb",
        note: "A \"quoted\" note",
        context: "left, target\nright",
        sourceApp: "Test Game",
        imagePath: "Images/target.png",
        timestamp: "2026-12-02T12:00:00Z"
    )
    let csvURL = directory.appendingPathComponent("Backlog.csv")
    let jsonURL = directory.appendingPathComponent("Backlog.json")
    let jsonlURL = directory.appendingPathComponent("Backlog.jsonl")

    #expect(try csvSinkAdd(path: csvURL.path, entry: entry) == .added)
    #expect(try csvSinkContains(path: csvURL.path, lemma: "target"))
    #expect(try csvSinkAdd(path: csvURL.path, entry: entry) == .duplicate)
    let csv = try String(contentsOf: csvURL, encoding: .utf8)
    #expect(csv.hasPrefix("lemma,translation,pos,note,context,source,date,image\n"))
    #expect(csv.contains("\"цель, \"\"точная\"\"\nвторая строка\""))

    #expect(try jsonSinkAdd(path: jsonURL.path, entry: entry) == .added)
    #expect(try jsonSinkContains(path: jsonURL.path, lemma: "target"))
    #expect(try jsonSinkAdd(path: jsonURL.path, entry: entry) == .duplicate)
    let jsonEntries = try #require(
        JSONSerialization.jsonObject(with: Data(contentsOf: jsonURL)) as? [[String: Any]]
    )
    #expect(jsonEntries.count == 1)
    #expect(jsonEntries[0]["lemma"] as? String == "Targeted")
    #expect(jsonEntries[0]["partOfSpeech"] as? String == "noun, verb")
    #expect(jsonEntries[0]["sourceApp"] as? String == "Test Game")
    #expect(jsonEntries[0]["imagePath"] as? String == "Images/target.png")

    #expect(try jsonlSinkAdd(path: jsonlURL.path, entry: entry) == .added)
    #expect(try jsonlSinkContains(path: jsonlURL.path, lemma: "target"))
    #expect(try jsonlSinkAdd(path: jsonlURL.path, entry: entry) == .duplicate)
    let jsonl = try String(contentsOf: jsonlURL, encoding: .utf8)
    let lines = jsonl.split(separator: "\n")
    #expect(lines.count == 1)
    let jsonlEntry = try #require(
        JSONSerialization.jsonObject(with: Data(lines[0].utf8)) as? [String: Any]
    )
    #expect(jsonlEntry["context"] as? String == "left, target\nright")
    #expect(jsonlEntry["imagePath"] as? String == "Images/target.png")
}
