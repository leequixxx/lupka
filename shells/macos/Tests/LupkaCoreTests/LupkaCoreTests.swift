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
    #expect(try String(contentsOf: backlogURL, encoding: .utf8) == "target :: цель 📷\n")

    let crop = try wordCropRect(
        word: ImageRect(x: 400, y: 300, width: 40, height: 20),
        frameWidth: 1_000,
        frameHeight: 800
    )
    #expect(crop == PixelRect(x: 290, y: 180, width: 260, height: 260))
    #expect(try imagePathForLemma(imagesDir: "Images", lemma: "Coffee / tea") == "Images/coffee-tea.png")
}
