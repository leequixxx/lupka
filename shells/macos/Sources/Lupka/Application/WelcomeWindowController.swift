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
    private(set) var window: NSWindow?

    init(
        onScreenRecordingSetup: @escaping () -> Void,
        isScreenRecordingGranted: @escaping () -> Bool = { false },
        onScreenRecordingGranted: @escaping () -> Void = {}
    ) {
        self.onScreenRecordingSetup = onScreenRecordingSetup
        self.isScreenRecordingGranted = isScreenRecordingGranted
        self.onScreenRecordingGranted = onScreenRecordingGranted
    }

    var isVisible: Bool {
        window?.isVisible == true
    }

    func show() {
        if window == nil {
            let viewController = WelcomeViewController(
                onScreenRecordingSetup: { [weak self] in self?.selectScreenRecording() }
            )
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: NSSize(width: 540, height: 560)),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: true
            )
            window.title = "Welcome to Lupka"
            window.contentViewController = viewController
            _ = viewController.view
            window.setContentSize(viewController.view.fittingSize)
            window.isReleasedWhenClosed = false
            window.delegate = self
            self.window = window
        }
        refreshScreenRecordingAccess()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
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
