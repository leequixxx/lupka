import AppKit

@MainActor
protocol ScreenRecordingGuiding: AnyObject {
    func show()
    func applicationDidBecomeActive()
}

enum ScreenRecordingGuideError: LocalizedError {
    case settingsUnavailable

    var errorDescription: String? {
        L10n.text("Lupka could not open the screen recording settings. Open System Settings and look for the permission that lets apps record the screen.")
    }
}

@MainActor
final class ScreenRecordingGuideController: ScreenRecordingGuiding {
    private static let accessUpdateDelay: Duration = .seconds(1)

    private let model: ScreenRecordingGuideModel
    private let appURL: URL?
    private let onError: (Error) -> Void
    private let settingsOpener: (URL) -> Bool
    private let settingsFrameProvider: () -> CGRect?
    private var window: ScreenRecordingGuidePanel?
    private var viewController: ScreenRecordingGuideViewController?
    private var trackingTimer: Timer?
    private var settingsClickMonitor: Any?
    private var isDragging = false
    private var accessRecheckDeadline: ContinuousClock.Instant?

    init(
        model: ScreenRecordingGuideModel,
        appURL: URL?,
        onError: @escaping (Error) -> Void,
        settingsOpener: @escaping (URL) -> Bool = { NSWorkspace.shared.open($0) },
        settingsWindowLocator: SystemSettingsWindowLocator = SystemSettingsWindowLocator(),
        settingsFrameProvider: (() -> CGRect?)? = nil
    ) {
        self.model = model
        self.appURL = appURL
        self.onError = onError
        self.settingsOpener = settingsOpener
        self.settingsFrameProvider = settingsFrameProvider ?? { settingsWindowLocator.windowFrame() }
    }

    var isVisible: Bool {
        window?.isVisible == true
    }

    func refreshLanguage() {
        guard let window else { return }
        let controller = makeViewController()
        window.title = L10n.text("Lupka Screen Recording")
        window.contentViewController = controller
        viewController = controller
        controller.render(model)
        updateVisibility()
    }

    func show() {
        model.recheckAccess()
        guard model.state == .required else {
            close()
            // An explicit setup request can follow a capture denial despite a positive preflight.
            openPrivacySettings()
            return
        }
        accessRecheckDeadline = nil
        makeWindowIfNeeded()
        viewController?.render(model)
        openPrivacySettings()
        startTrackingSettingsWindow()
        startMonitoringSettingsClicks()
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

    func hideForDrag() {
        isDragging = true
        window?.orderOut(nil)
    }

    func dragDidEnd(copied: Bool) {
        guard isDragging else { return }
        isDragging = false
        // Any app can accept the file. Give Settings time to present authentication.
        accessRecheckDeadline = copied ? ContinuousClock.now + Self.accessUpdateDelay : nil
        refresh()
    }

    func close() {
        if let settingsClickMonitor {
            NSEvent.removeMonitor(settingsClickMonitor)
            self.settingsClickMonitor = nil
        }
        trackingTimer?.invalidate()
        trackingTimer = nil
        isDragging = false
        accessRecheckDeadline = nil
        window?.close()
        window = nil
        viewController = nil
    }

    private func refresh() {
        guard window != nil else { return }
        guard !finishIfAccessGranted() else { return }
        updateVisibility()
    }

    private func finishIfAccessGranted() -> Bool {
        model.recheckAccess()
        guard model.state == .granted else { return false }
        close()
        return true
    }

    private func updateVisibility() {
        guard window != nil, !isDragging else {
            return
        }
        guard let settingsFrame = settingsFrameProvider() else {
            if accessRecheckDeadline != nil {
                // Access can update shortly after the authentication window closes.
                accessRecheckDeadline = ContinuousClock.now + Self.accessUpdateDelay
            }
            window?.orderOut(nil)
            return
        }
        if let deadline = accessRecheckDeadline {
            if ContinuousClock.now >= deadline {
                accessRecheckDeadline = nil
                guard !finishIfAccessGranted() else { return }
            } else if !isVisible {
                return
            }
        }
        window?.showBesidePrivacySettings(settingsFrame: settingsFrame)
    }

    private func startTrackingSettingsWindow() {
        guard trackingTimer == nil else {
            return
        }
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateVisibility()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        trackingTimer = timer
    }

    private func startMonitoringSettingsClicks() {
        guard settingsClickMonitor == nil else { return }
        settingsClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            MainActor.assumeIsolated {
                self?.settingsMouseDown(event)
            }
        }
    }

    func settingsMouseDown(_ event: NSEvent) {
        guard window != nil, !isDragging, let point = event.cgEvent?.unflippedLocation,
              settingsFrameProvider()?.contains(point) == true else { return }
        accessRecheckDeadline = ContinuousClock.now + Self.accessUpdateDelay
    }

    private func makeWindowIfNeeded() {
        guard window == nil else {
            return
        }
        let controller = makeViewController()
        viewController = controller
        window = ScreenRecordingGuidePanel(contentViewController: controller)
    }

    private func makeViewController() -> ScreenRecordingGuideViewController {
        ScreenRecordingGuideViewController(
            appURL: appURL,
            actions: ScreenRecordingGuideViewController.Actions(
                close: { [weak self] in self?.close() },
                dragStarted: { [weak self] in self?.hideForDrag() },
                dragEnded: { [weak self] copied in self?.dragDidEnd(copied: copied) }
            )
        )
    }
}
