import AppKit
import LupkaCore

let info = coreInfo()
writeToConsole("\(info.name) \(info.version)")

let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let activeProfileRecognitionLanguages = ["en-US"]
let coordinator = LookupCoordinator(
    capturer: ScreenCaptureService(),
    pointerLocator: PointerLocator(),
    lookupFlow: OCRLookupFlow(
        recognitionLanguages: activeProfileRecognitionLanguages,
        onResult: { _ in }
    ),
    onError: presentError
)
let delegate = AppDelegate(coordinator: coordinator, onError: presentError)
application.delegate = delegate
application.run()
