import AppKit

@MainActor
protocol ScreenRecordingGuiding: AnyObject {
    func show()
    func applicationDidBecomeActive()
}

enum ScreenRecordingGuideError: LocalizedError {
    case settingsUnavailable

    var errorDescription: String? {
        "Lupka could not open Privacy & Security. Open System Settings manually and select Screen Recording."
    }
}

@MainActor
final class ScreenRecordingGuideController: ScreenRecordingGuiding {
    typealias RecoveryPresenter = (Bool, @escaping () -> Void, @escaping () -> Void) -> Void

    private let model: ScreenRecordingGuideModel
    private let appURL: URL?
    private let onResumeLookup: () -> Void
    private let onError: (Error) -> Void
    private let settingsOpener: (URL) -> Bool
    private let settingsFrameProvider: () -> CGRect?
    private let recoveryPresenter: RecoveryPresenter
    private let relaunchScheduler: (URL) throws -> Void
    private let terminate: () -> Void
    private var window: ScreenRecordingGuidePanel?
    private var viewController: ScreenRecordingGuideViewController?
    private var trackingTimer: Timer?
    private var isDragging = false
    private var isWaitingForDropAuthorization = false

    init(
        model: ScreenRecordingGuideModel,
        appURL: URL?,
        onResumeLookup: @escaping () -> Void,
        onError: @escaping (Error) -> Void,
        settingsOpener: @escaping (URL) -> Bool = { NSWorkspace.shared.open($0) },
        settingsWindowLocator: SystemSettingsWindowLocator = SystemSettingsWindowLocator(),
        settingsFrameProvider: (() -> CGRect?)? = nil,
        recoveryPresenter: @escaping RecoveryPresenter = { canRelaunch, onResume, onRelaunch in
            presentScreenRecordingRecovery(
                canRelaunch: canRelaunch,
                onResume: onResume,
                onRelaunch: onRelaunch
            )
        },
        relaunchScheduler: @escaping (URL) throws -> Void = { try AppRelauncher().schedule(appURL: $0) },
        terminate: @escaping () -> Void = { NSApplication.shared.terminate(nil) }
    ) {
        self.model = model
        self.appURL = appURL
        self.onResumeLookup = onResumeLookup
        self.onError = onError
        self.settingsOpener = settingsOpener
        self.settingsFrameProvider = settingsFrameProvider ?? { settingsWindowLocator.windowFrame() }
        self.recoveryPresenter = recoveryPresenter
        self.relaunchScheduler = relaunchScheduler
        self.terminate = terminate
    }

    var isVisible: Bool {
        window?.isVisible == true
    }

    func show() {
        model.recheckAccess()
        guard model.state == .required else {
            completeSetup()
            return
        }
        isWaitingForDropAuthorization = false
        makeWindowIfNeeded()
        render()
        openPrivacySettings()
        startTrackingSettingsWindow()
    }

    func applicationDidBecomeActive() {
        guard window != nil else {
            return
        }
        refresh()
    }

    func openPrivacySettings() {
        guard settingsOpener(ScreenRecordingGuideModel.privacySettingsURL) else {
            onError(ScreenRecordingGuideError.settingsUnavailable)
            return
        }
        updateVisibility()
    }

    func resumeLookup() {
        model.recheckAccess()
        guard model.state == .granted else {
            show()
            return
        }
        close()
        onResumeLookup()
    }

    func relaunch() {
        model.recheckAccess()
        guard model.state == .granted, let appURL else {
            show()
            return
        }
        do {
            try relaunchScheduler(appURL)
            terminate()
        } catch {
            onError(error)
        }
    }

    func hideForDrag() {
        isDragging = true
        window?.orderOut(nil)
    }

    func dragDidEnd(completed: Bool) {
        isDragging = false
        isWaitingForDropAuthorization = completed
        if !completed {
            updateVisibility()
        }
    }

    func close() {
        trackingTimer?.invalidate()
        trackingTimer = nil
        isDragging = false
        isWaitingForDropAuthorization = false
        window?.close()
        window = nil
        viewController = nil
    }

    private func refresh() {
        model.recheckAccess()
        guard model.state == .required else {
            completeSetup()
            return
        }
        render()
        updateVisibility()
    }

    private func completeSetup() {
        close()
        recoveryPresenter(
            appURL != nil,
            { [weak self] in self?.resumeLookup() },
            { [weak self] in self?.relaunch() }
        )
    }

    private func updateVisibility() {
        guard window != nil, !isDragging, !isWaitingForDropAuthorization else {
            return
        }
        guard let settingsFrame = settingsFrameProvider() else {
            window?.orderOut(nil)
            return
        }
        window?.showBesidePrivacySettings(settingsFrame: settingsFrame)
    }

    private func startTrackingSettingsWindow() {
        guard trackingTimer == nil else {
            return
        }
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        trackingTimer = timer
    }

    private func makeWindowIfNeeded() {
        guard window == nil else {
            return
        }
        let viewController = ScreenRecordingGuideViewController(
            appURL: appURL,
            actions: ScreenRecordingGuideViewController.Actions(
                close: { [weak self] in self?.close() },
                dragStarted: { [weak self] in self?.hideForDrag() },
                dragEnded: { [weak self] completed in self?.dragDidEnd(completed: completed) }
            )
        )
        self.viewController = viewController
        window = ScreenRecordingGuidePanel(contentViewController: viewController)
    }

    private func render() {
        _ = viewController?.view
        if let viewController {
            viewController.render(model)
            window?.setContentSize(viewController.view.fittingSize)
        }
    }
}
