import AppKit
import LupkaCore

let info = coreInfo()
writeToConsole("\(info.name) \(info.version)")

let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let activeProfileRecognitionLanguages = ["en-US"]
let environment = ProcessInfo.processInfo.environment
let translator: (any Translating)?
if let baseURL = environment["LUPKA_OPENAI_BASE_URL"], let model = environment["LUPKA_OPENAI_MODEL"] {
    translator = OpenAITranslationService(
        baseURL: baseURL,
        model: model,
        reasoningEffort: environment["LUPKA_OPENAI_REASONING_EFFORT"],
        apiKeyStore: KeychainAPIKeyStore(),
        onEvent: { event in
            switch event {
            case .started:
                writeToConsole("Translation request started (model: \(model)).")
            case .finished:
                writeToConsole("Translation response received.")
            }
        }
    )
} else {
    translator = nil
}
let coordinator = LookupCoordinator(
    capturer: ScreenCaptureService(),
    pointerLocator: PointerLocator(),
    lookupFlow: OCRLookupFlow(
        recognitionLanguages: activeProfileRecognitionLanguages,
        sourceLanguage: environment["LUPKA_SOURCE_LANGUAGE"] ?? "English",
        targetLanguage: environment["LUPKA_TARGET_LANGUAGE"] ?? "Russian",
        translator: translator,
        onTranslation: { _ in },
        onResult: { _ in }
    ),
    onError: presentError
)
let delegate = AppDelegate(coordinator: coordinator, onError: presentError)
application.delegate = delegate
application.run()
