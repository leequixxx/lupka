import AppKit
import LupkaCore

let info = coreInfo()
writeDiagnostic("\(info.name) \(info.version)")

let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let activeProfileRecognitionLanguages = ["en-US"]
let environment = ProcessInfo.processInfo.environment
let apiKeyStore = KeychainAPIKeyStore()
let authentication = OpenAITranslationService.Authentication(
    rawValue: environment["LUPKA_OPENAI_AUTH"] ?? "keychain"
)
let translator: (any Translating)?
if let baseURL = environment["LUPKA_OPENAI_BASE_URL"], let model = environment["LUPKA_OPENAI_MODEL"] {
    translator = OpenAITranslationService(
        baseURL: baseURL,
        model: model,
        reasoningEffort: environment["LUPKA_OPENAI_REASONING_EFFORT"],
        authentication: authentication,
        apiKeyStore: apiKeyStore,
        onEvent: { event in
            switch event {
            case .started:
                writeDiagnostic("Translation request started (model: \(model)).")
            case .finished(let milliseconds):
                writeDiagnostic("Translation response received in \(milliseconds) ms.")
            }
        }
    )
} else {
    translator = UnavailableTranslationService()
}
let providerKeyAuthorizer: (() async throws -> Void)?
if environment["LUPKA_OPENAI_BASE_URL"] != nil,
   environment["LUPKA_OPENAI_MODEL"] != nil,
   authentication == .keychain {
    providerKeyAuthorizer = {
        _ = try await Task.detached(priority: .userInitiated) {
            try apiKeyStore.readAPIKey(allowingInteraction: true)
        }.value
    }
} else {
    providerKeyAuthorizer = nil
}
let backlogURL = environment["LUPKA_BACKLOG_FILE"].map {
    URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath)
} ?? FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Lupka/Backlog.md")
let imagesDirectoryURL = environment["LUPKA_BACKLOG_IMAGES_DIR"].map {
    URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath)
} ?? backlogURL.deletingLastPathComponent().appendingPathComponent("Images")
let backlog = MarkdownBacklog(backlogURL: backlogURL, imagesDirectoryURL: imagesDirectoryURL)
let bundleURL = Bundle.main.bundleURL
let installedAppURL = bundleURL.pathExtension == "app" ? bundleURL : nil
let screenCapturePermission = ScreenCapturePermission()
let screenRecordingGuide = ScreenRecordingGuideController(
    model: ScreenRecordingGuideModel(permission: screenCapturePermission),
    appURL: installedAppURL,
    onError: presentError
)
let popupController = PopupController(
    saveHandler: { capture, selection, translation in
        try backlog.save(capture: capture, selection: selection, translation: translation)
    },
    containsLemma: { lemma in
        (try? backlog.contains(lemma: lemma)) ?? false
    },
    onScreenRecordingSetup: screenRecordingGuide.show
)
let welcomeController = WelcomeWindowController(
    onScreenRecordingSetup: screenRecordingGuide.show,
    isScreenRecordingGranted: screenCapturePermission.hasAccess,
    onScreenRecordingGranted: screenRecordingGuide.close,
    onLanguageChange: {
        popupController.refreshLanguage()
        screenRecordingGuide.refreshLanguage()
    }
)
let coordinator = LookupCoordinator(
    capturer: ScreenCaptureService(permission: screenCapturePermission),
    pointerLocator: PointerLocator(),
    lookupFlow: OCRLookupFlow(
        recognitionLanguages: activeProfileRecognitionLanguages,
        sourceLanguage: environment["LUPKA_SOURCE_LANGUAGE"] ?? "English",
        targetLanguage: environment["LUPKA_TARGET_LANGUAGE"] ?? "Russian",
        translator: translator,
        onTranslation: { translation in
            popupController.showTranslation(translation)
        },
        onAuthorizationRequired: { authorizationHandler in
            popupController.showAuthorizationRequired(using: authorizationHandler)
        },
        onResult: { selection, capture in
            popupController.showLoading(for: selection, in: capture, at: capture.pointer)
        }
    ),
    sourceApp: {
        NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
    },
    onCaptureSucceeded: {
        screenRecordingGuide.close()
        welcomeController.refreshScreenRecordingAccess()
    },
    onError: { error in
        welcomeController.refreshScreenRecordingAccess()
        popupController.showError(error)
    },
    popup: popupController,
    onOCRPopupPresented: { milliseconds in
        writeDiagnostic("OCR popup presented in \(milliseconds) ms.")
    }
)
let delegate = AppDelegate(
    coordinator: coordinator,
    onError: presentError,
    popup: popupController,
    providerKeyAuthorizer: providerKeyAuthorizer,
    screenRecordingGuide: screenRecordingGuide,
    welcome: welcomeController,
    screenCapturePermission: screenCapturePermission,
    isWelcomeOnLaunchEnabled: environment["LUPKA_DISABLE_ONBOARDING"] != "1"
)
application.delegate = delegate
application.run()
