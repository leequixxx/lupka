import AppKit

@MainActor
protocol WelcomePresenting: AnyObject {
    func show()
}

@MainActor
final class WelcomeWindowController: WelcomePresenting {
    private let onScreenRecordingSetup: () -> Void
    private let isScreenRecordingGranted: () -> Bool
    private var window: NSWindow?

    init(
        onScreenRecordingSetup: @escaping () -> Void,
        isScreenRecordingGranted: @escaping () -> Bool = { false }
    ) {
        self.onScreenRecordingSetup = onScreenRecordingSetup
        self.isScreenRecordingGranted = isScreenRecordingGranted
    }

    var isVisible: Bool {
        window?.isVisible == true
    }

    func show() {
        if window == nil {
            let viewController = WelcomeViewController(
                onScreenRecordingSetup: { [weak self] in self?.selectScreenRecording() },
                isScreenRecordingGranted: isScreenRecordingGranted()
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
            self.window = window
        }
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
        window = nil
    }
}
