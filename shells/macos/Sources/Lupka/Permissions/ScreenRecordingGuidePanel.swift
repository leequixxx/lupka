import AppKit

@MainActor
final class ScreenRecordingGuidePanel: NSPanel {
    init(contentViewController: NSViewController) {
        super.init(
            contentRect: NSRect(origin: .zero, size: NSSize(width: 540, height: 180)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        title = "Lupka Screen Recording"
        self.contentViewController = contentViewController
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func attach(to settingsFrame: CGRect?) {
        let screen = NSScreen.main ?? NSScreen.screens.first
        if let visibleFrame = screen?.visibleFrame {
            setFrameOrigin(
                ScreenRecordingGuidePositioner.origin(
                    windowSize: frame.size,
                    settingsFrame: settingsFrame,
                    visibleFrame: visibleFrame
                )
            )
        }
    }

    func showBesidePrivacySettings(settingsFrame: CGRect? = nil) {
        attach(to: settingsFrame)
        orderFrontRegardless()
    }
}

enum ScreenRecordingGuidePositioner {
    static func origin(
        windowSize: CGSize,
        settingsFrame: CGRect?,
        visibleFrame: CGRect
    ) -> CGPoint {
        let padding: CGFloat = 12
        let minimumX = visibleFrame.minX + padding
        let maximumX = max(minimumX, visibleFrame.maxX - windowSize.width - padding)
        let minimumY = visibleFrame.minY + padding
        let maximumY = max(minimumY, visibleFrame.maxY - windowSize.height - padding)
        let anchorFrame = settingsFrame ?? visibleFrame
        let desiredX = anchorFrame.midX - windowSize.width / 2
        let desiredY = settingsFrame.map { $0.minY + padding } ?? visibleFrame.minY + padding
        return CGPoint(
            x: min(max(desiredX, minimumX), maximumX),
            y: min(max(desiredY, minimumY), maximumY)
        )
    }
}
