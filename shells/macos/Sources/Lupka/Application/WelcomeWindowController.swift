import AppKit

@MainActor
protocol WelcomePresenting: AnyObject {
    func show()
    func refreshScreenRecordingAccess()
}

@MainActor
final class WelcomeWindowController: NSObject, WelcomePresenting, NSWindowDelegate {
    private let onScreenRecordingSetup: () -> Void
    private let isScreenRecordingGranted: () -> Bool
    private let onScreenRecordingGranted: () -> Void
    private let onLanguageChange: () -> Void
    private(set) var window: NSWindow?

    init(
        onScreenRecordingSetup: @escaping () -> Void,
        isScreenRecordingGranted: @escaping () -> Bool = { false },
        onScreenRecordingGranted: @escaping () -> Void = {},
        onLanguageChange: @escaping () -> Void = {}
    ) {
        self.onScreenRecordingSetup = onScreenRecordingSetup
        self.isScreenRecordingGranted = isScreenRecordingGranted
        self.onScreenRecordingGranted = onScreenRecordingGranted
        self.onLanguageChange = onLanguageChange
    }

    var isVisible: Bool {
        window?.isVisible == true
    }

    func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: NSSize(width: 540, height: 560)),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: true
            )
            installContent(in: window)
            window.isReleasedWhenClosed = false
            window.delegate = self
            self.window = window
        }
        refreshScreenRecordingAccess()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private func installContent(in window: NSWindow) {
        let controller = WelcomeViewController(
            onScreenRecordingSetup: { [weak self] in self?.selectScreenRecording() },
            isScreenRecordingGranted: isScreenRecordingGranted(),
            onLanguageChange: { [weak self] in self?.refreshLanguage() }
        )
        window.title = L10n.text("Welcome to Lupka")
        window.contentViewController = controller
        window.setContentSize(controller.view.fittingSize)
    }

    private func refreshLanguage() {
        guard let window else { return }
        let topLeft = NSPoint(x: window.frame.minX, y: window.frame.maxY)
        let visibleFrame = window.screen?.visibleFrame
        let previousPicker = (window.contentViewController as? WelcomeViewController)?.languagePicker
        let restorePickerFocus = previousPicker != nil && window.firstResponder === previousPicker
        installContent(in: window)
        window.setFrameTopLeftPoint(Self.topLeftAfterLanguageChange(
            topLeft, windowHeight: window.frame.height, visibleFrame: visibleFrame
        ))
        if restorePickerFocus, let controller = window.contentViewController as? WelcomeViewController {
            window.makeFirstResponder(controller.languagePicker)
        }
        onLanguageChange()
    }

    static func topLeftAfterLanguageChange(
        _ topLeft: NSPoint,
        windowHeight: CGFloat,
        visibleFrame: NSRect?
    ) -> NSPoint {
        guard let visibleFrame else { return topLeft }
        return NSPoint(x: topLeft.x, y: max(topLeft.y, visibleFrame.minY + windowHeight))
    }

    func selectScreenRecording() {
        guard !isScreenRecordingGranted() else {
            return
        }
        close()
        onScreenRecordingSetup()
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }

    func refreshScreenRecordingAccess() {
        guard let controller = window?.contentViewController as? WelcomeViewController else { return }
        let isGranted = isScreenRecordingGranted()
        controller.updateScreenRecordingAccess(isGranted: isGranted)
        if isGranted {
            onScreenRecordingGranted()
        }
    }
}
