import AppKit
import Darwin

@MainActor
final class ScreenRecordingGuidePanel: NSPanel {
    // AppKit sets the application cursor, but WindowServer may keep displaying the
    // active application's cursor. Resolve this SPI at runtime for background hover.
    private static let setBackgroundCursor: ((Bool) -> Void)? = {
        typealias ConnectionID = @convention(c) () -> Int32
        typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        guard let process = dlopen(nil, RTLD_LAZY),
              let connectionSymbol = dlsym(process, "CGSMainConnectionID"),
              let propertySymbol = dlsym(process, "CGSSetConnectionProperty") else { return nil }
        let connectionID = unsafeBitCast(connectionSymbol, to: ConnectionID.self)
        let setProperty = unsafeBitCast(propertySymbol, to: SetProperty.self)
        return { enabled in
            let connection = connectionID()
            let value: CFBoolean = enabled ? kCFBooleanTrue : kCFBooleanFalse
            _ = setProperty(connection, connection, "SetsCursorInBackground" as CFString, value)
        }
    }()
    private var isShowingDragCursor = false

    init(contentViewController: ScreenRecordingGuideViewController) {
        super.init(
            contentRect: NSRect(origin: .zero, size: NSSize(width: 540, height: 140)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        title = "Lupka Screen Recording"
        self.contentViewController = contentViewController
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        acceptsMouseMovedEvents = true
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

    func showDragCursor() {
        guard isVisible else { return }
        if !isShowingDragCursor {
            Self.setBackgroundCursor?(true)
            isShowingDragCursor = true
        }
        NSCursor.openHand.set()
    }

    func clearDragCursor() {
        guard isShowingDragCursor else { return }
        isShowingDragCursor = false
        if NSCursor.current == .openHand {
            NSCursor.arrow.set()
        }
        Self.setBackgroundCursor?(false)
    }

    override func orderOut(_ sender: Any?) {
        clearDragCursor()
        super.orderOut(sender)
    }

    override func close() {
        clearDragCursor()
        super.close()
    }

    func showBesidePrivacySettings(settingsFrame: CGRect) {
        let screen = NSScreen.screens.max {
            let first = $0.frame.intersection(settingsFrame)
            let second = $1.frame.intersection(settingsFrame)
            return first.width * first.height < second.width * second.height
        }
        guard let visibleFrame = screen?.visibleFrame,
              let controller = contentViewController as? ScreenRecordingGuideViewController else { return }
        let paneFrame = ScreenRecordingGuidePositioner.contentFrame(in: settingsFrame)
        let width = min(paneFrame.width, visibleFrame.width - 24)
        let size = controller.fittingSize(forWidth: width)
        let origin = ScreenRecordingGuidePositioner.origin(
            windowSize: size,
            settingsFrame: paneFrame,
            visibleFrame: visibleFrame
        )
        let targetFrame = CGRect(origin: origin, size: size)
        if frame != targetFrame {
            setFrame(targetFrame, display: true)
        }
        if !isVisible {
            orderFrontRegardless()
        }
    }
}

enum ScreenRecordingGuidePositioner {
    static func contentFrame(in settingsFrame: CGRect) -> CGRect {
        // CoreGraphics exposes the window bounds. Reserve the usual Settings sidebar width.
        let sidebarWidth = min(232, max(0, settingsFrame.width - 320))
        return CGRect(
            x: settingsFrame.minX + sidebarWidth,
            y: settingsFrame.minY,
            width: settingsFrame.width - sidebarWidth,
            height: settingsFrame.height
        )
    }

    static func origin(
        windowSize: CGSize,
        settingsFrame: CGRect,
        visibleFrame: CGRect
    ) -> CGPoint {
        let padding: CGFloat = 12
        let minimumX = visibleFrame.minX + padding
        let maximumX = max(minimumX, visibleFrame.maxX - windowSize.width - padding)
        let minimumY = visibleFrame.minY + padding
        let maximumY = max(minimumY, visibleFrame.maxY - windowSize.height - padding)
        return CGPoint(
            x: min(max(settingsFrame.midX - windowSize.width / 2, minimumX), maximumX),
            y: min(max(settingsFrame.minY - windowSize.height - padding, minimumY), maximumY)
        )
    }
}
