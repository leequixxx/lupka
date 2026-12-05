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
    private let model: ScreenRecordingGuideModel
    private let appURL: URL?
    private let onResumeLookup: () -> Void
    private let onError: (Error) -> Void
    private let settingsOpener: (URL) -> Bool
    private let settingsWindowLocator: SystemSettingsWindowLocator
    private let relaunchScheduler: (URL) throws -> Void
    private let activate: () -> Void
    private let terminate: () -> Void
    private var window: ScreenRecordingGuidePanel?
    private var viewController: ScreenRecordingGuideViewController?
    private var trackingTimer: Timer?

    init(
        model: ScreenRecordingGuideModel,
        appURL: URL?,
        onResumeLookup: @escaping () -> Void,
        onError: @escaping (Error) -> Void,
        settingsOpener: @escaping (URL) -> Bool = { NSWorkspace.shared.open($0) },
        settingsWindowLocator: SystemSettingsWindowLocator = SystemSettingsWindowLocator(),
        relaunchScheduler: @escaping (URL) throws -> Void = { try AppRelauncher().schedule(appURL: $0) },
        activate: @escaping () -> Void = { NSApplication.shared.activate(ignoringOtherApps: true) },
        terminate: @escaping () -> Void = { NSApplication.shared.terminate(nil) }
    ) {
        self.model = model
        self.appURL = appURL
        self.onResumeLookup = onResumeLookup
        self.onError = onError
        self.settingsOpener = settingsOpener
        self.settingsWindowLocator = settingsWindowLocator
        self.relaunchScheduler = relaunchScheduler
        self.activate = activate
        self.terminate = terminate
    }

    var isVisible: Bool {
        window?.isVisible == true
    }

    func show() {
        makeWindowIfNeeded()
        model.recheckAccess()
        render()
        if model.state == .required {
            openPrivacySettings()
        } else {
            window?.showBesidePrivacySettings(settingsFrame: settingsWindowLocator.windowFrame())
            activate()
        }
        startTrackingSettingsWindow()
    }

    func applicationDidBecomeActive() {
        guard isVisible else {
            return
        }
        model.recheckAccess()
        render()
    }

    func requestAccess() {
        activate()
        model.requestAccess()
        render()
    }

    func openPrivacySettings() {
        guard settingsOpener(ScreenRecordingGuideModel.privacySettingsURL) else {
            onError(ScreenRecordingGuideError.settingsUnavailable)
            return
        }
        window?.showBesidePrivacySettings(settingsFrame: settingsWindowLocator.windowFrame())
    }

    func resumeLookup() {
        model.recheckAccess()
        guard model.state == .granted else {
            render()
            openPrivacySettings()
            return
        }
        close()
        onResumeLookup()
    }

    func relaunch() {
        model.recheckAccess()
        guard model.state == .granted, let appURL else {
            render()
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
        window?.orderOut(nil)
    }

    func dragDidEnd(completed: Bool) {
        guard !completed else {
            return
        }
        window?.showBesidePrivacySettings(settingsFrame: settingsWindowLocator.windowFrame())
    }

    func close() {
        trackingTimer?.invalidate()
        trackingTimer = nil
        window?.close()
        window = nil
        viewController = nil
    }

    private func startTrackingSettingsWindow() {
        guard trackingTimer == nil else {
            return
        }
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isVisible else {
                    return
                }
                self.window?.attach(to: self.settingsWindowLocator.windowFrame())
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
                requestAccess: { [weak self] in self?.requestAccess() },
                resumeLookup: { [weak self] in self?.resumeLookup() },
                relaunch: { [weak self] in self?.relaunch() },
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
            window?.attach(to: settingsWindowLocator.windowFrame())
        }
    }
}
