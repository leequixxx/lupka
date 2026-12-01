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
