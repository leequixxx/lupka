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
        authentication: .init(rawValue: environment["LUPKA_OPENAI_AUTH"] ?? "keychain"),
        apiKeyStore: KeychainAPIKeyStore(),
        onEvent: { event in
            switch event {
            case .started:
                writeToConsole("Translation request started (model: \(model)).")
            case .finished(let milliseconds):
                writeToConsole("Translation response received in \(milliseconds) ms.")
            }
        }
    )
} else {
    translator = UnavailableTranslationService()
}
let backlogURL = environment["LUPKA_BACKLOG_FILE"].map {
    URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath)
} ?? FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Lupka/Backlog.md")
let imagesDirectoryURL = environment["LUPKA_BACKLOG_IMAGES_DIR"].map {
    URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath)
} ?? backlogURL.deletingLastPathComponent().appendingPathComponent("Images")
let backlog = MarkdownBacklog(backlogURL: backlogURL, imagesDirectoryURL: imagesDirectoryURL)
let popupController = PopupController(
    saveHandler: { capture, selection, translation in
        try backlog.save(capture: capture, selection: selection, translation: translation)
    },
    containsLemma: { lemma in
        (try? backlog.contains(lemma: lemma)) ?? false
    }
)
let coordinator = LookupCoordinator(
    capturer: ScreenCaptureService(),
    pointerLocator: PointerLocator(),
    lookupFlow: OCRLookupFlow(
        recognitionLanguages: activeProfileRecognitionLanguages,
        sourceLanguage: environment["LUPKA_SOURCE_LANGUAGE"] ?? "English",
        targetLanguage: environment["LUPKA_TARGET_LANGUAGE"] ?? "Russian",
        translator: translator,
        onTranslation: { translation in
            popupController.showTranslation(translation)
        },
        onResult: { selection, capture in
            popupController.showLoading(for: selection, in: capture, at: capture.pointer)
        }
    ),
    sourceApp: {
        NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
    },
    onError: { error in
        popupController.showError(error)
    },
    popup: popupController,
    onOCRPopupPresented: { milliseconds in
        writeToConsole("OCR popup presented in \(milliseconds) ms.")
    }
)
let delegate = AppDelegate(
    coordinator: coordinator,
    onError: presentError,
    popup: popupController
)
application.delegate = delegate
application.run()
