import AppKit

@MainActor
final class ScreenRecordingGuidePanel: NSPanel {
    init(contentViewController: NSViewController) {
        super.init(
            contentRect: NSRect(origin: .zero, size: NSSize(width: 380, height: 480)),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        title = "Lupka Screen Recording"
        self.contentViewController = contentViewController
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func showBesidePrivacySettings() {
        let screen = NSScreen.main ?? NSScreen.screens.first
        if let visibleFrame = screen?.visibleFrame {
            setFrameOrigin(
                ScreenRecordingGuidePositioner.origin(
                    windowSize: frame.size,
                    visibleFrame: visibleFrame
                )
            )
        }
        orderFrontRegardless()
    }
}

enum ScreenRecordingGuidePositioner {
    static func origin(windowSize: CGSize, visibleFrame: CGRect) -> CGPoint {
        let padding: CGFloat = 20
        let maximumY = max(
            visibleFrame.minY + padding,
            visibleFrame.maxY - windowSize.height - padding
        )
        return CGPoint(
            x: visibleFrame.minX + padding,
            y: min(max(visibleFrame.midY - windowSize.height / 2, visibleFrame.minY + padding), maximumY)
        )
    }
}
