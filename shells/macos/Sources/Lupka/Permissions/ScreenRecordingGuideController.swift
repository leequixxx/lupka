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
    private let relaunchScheduler: (URL) throws -> Void
    private let activate: () -> Void
    private let terminate: () -> Void
    private var window: ScreenRecordingGuidePanel?
    private var viewController: ScreenRecordingGuideViewController?

    init(
        model: ScreenRecordingGuideModel,
        appURL: URL?,
        onResumeLookup: @escaping () -> Void,
        onError: @escaping (Error) -> Void,
        settingsOpener: @escaping (URL) -> Bool = { NSWorkspace.shared.open($0) },
        relaunchScheduler: @escaping (URL) throws -> Void = { try AppRelauncher().schedule(appURL: $0) },
        activate: @escaping () -> Void = { NSApplication.shared.activate(ignoringOtherApps: true) },
        terminate: @escaping () -> Void = { NSApplication.shared.terminate(nil) }
    ) {
        self.model = model
        self.appURL = appURL
        self.onResumeLookup = onResumeLookup
        self.onError = onError
        self.settingsOpener = settingsOpener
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
        window?.showBesidePrivacySettings()
        activate()
    }

    func applicationDidBecomeActive() {
        guard isVisible else {
            return
        }
        model.recheckAccess()
        render()
    }

    func requestAccess() {
        model.requestAccess()
        render()
        if model.state == .required {
            openPrivacySettings()
        }
    }

    func openPrivacySettings() {
        guard settingsOpener(ScreenRecordingGuideModel.privacySettingsURL) else {
            onError(ScreenRecordingGuideError.settingsUnavailable)
            return
        }
        window?.showBesidePrivacySettings()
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

    func close() {
        window?.close()
        window = nil
        viewController = nil
    }

    private func makeWindowIfNeeded() {
        guard window == nil else {
            return
        }
        let viewController = ScreenRecordingGuideViewController(
            appURL: appURL,
            actions: ScreenRecordingGuideViewController.Actions(
                requestAccess: { [weak self] in self?.requestAccess() },
                openSettings: { [weak self] in self?.openPrivacySettings() },
                resumeLookup: { [weak self] in self?.resumeLookup() },
                relaunch: { [weak self] in self?.relaunch() },
                close: { [weak self] in self?.close() }
            )
        )
        self.viewController = viewController
        window = ScreenRecordingGuidePanel(contentViewController: viewController)
    }

    private func render() {
        _ = viewController?.view
        if let viewController {
            viewController.render(model)
        }
    }
}
