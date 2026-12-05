import AppKit
import Foundation
import OSLog

private let diagnosticLogger = Logger(subsystem: "io.lupka.app", category: "Diagnostics")

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let coordinator: LookupCoordinator
    private let popup: (any PopupDismissing)?
    private let hotKey: CarbonHotKey
    private let onError: (Error) -> Void
    private let screenRecordingGuide: (any ScreenRecordingGuiding)?
    private let welcome: (any WelcomePresenting)?
    private let onboardingStore: (any OnboardingStoring)?
    private let statusItem: StatusItemController

    init(
        coordinator: LookupCoordinator,
        onError: @escaping (Error) -> Void,
        popup: (any PopupDismissing)? = nil,
        providerKeyAuthorizer: (() async throws -> Void)? = nil,
        screenRecordingGuide: (any ScreenRecordingGuiding)? = nil,
        welcome: (any WelcomePresenting)? = nil,
        onboardingStore: (any OnboardingStoring)? = nil
    ) {
        self.coordinator = coordinator
        self.onError = onError
        self.popup = popup
        self.screenRecordingGuide = screenRecordingGuide
        self.welcome = welcome
        self.onboardingStore = onboardingStore
        let onScreenRecordingSetup: (() -> Void)?
        if let welcome {
            onScreenRecordingSetup = { welcome.show() }
        } else if let screenRecordingGuide {
            onScreenRecordingSetup = { screenRecordingGuide.show() }
        } else {
            onScreenRecordingSetup = nil
        }
        statusItem = StatusItemController(
            providerKeyAuthorizer: providerKeyAuthorizer,
            onScreenRecordingSetup: onScreenRecordingSetup,
            onError: onError
        )
        hotKey = CarbonHotKey {
            Task {
                await coordinator.handleHotKey()
            }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.start()
        do {
            try hotKey.start()
            writeDiagnostic("Lupka is running. Press \(HotKeyDefinition.default.displayName) to look up a word.")
        } catch {
            onError(error)
        }
        presentWelcomeIfNeeded()
    }

    func presentWelcomeIfNeeded() {
        if let welcome, let onboardingStore, !onboardingStore.hasPresentedWelcome {
            welcome.show()
            onboardingStore.markWelcomePresented()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        screenRecordingGuide?.applicationDidBecomeActive()
    }

    func applicationWillTerminate(_ notification: Notification) {
        popup?.dismiss()
        hotKey.stop()
    }
}

@MainActor
func presentError(_ error: Error) {
    let message = error.localizedDescription
    writeToConsole("Error: \(message)", to: FileHandle.standardError)

    let alert = NSAlert()
    alert.alertStyle = .critical
    alert.messageText = "Lupka"
    alert.informativeText = message
    alert.addButton(withTitle: "OK")
    alert.runModal()
}

func writeToConsole(_ message: String, to handle: FileHandle = .standardOutput) {
    handle.write(Data("\(message)\n".utf8))
}

func writeDiagnostic(_ message: String) {
    writeToConsole(message)
    diagnosticLogger.log("\(message, privacy: .public)")
}
