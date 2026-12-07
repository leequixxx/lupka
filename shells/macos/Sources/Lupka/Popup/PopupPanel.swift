import AppKit

final class PopupPanel: NSPanel, NSWindowDelegate {
    private let onClose: () -> Void
    private var managesCursor = false
    private var placementScreen: NSScreen?

    init(contentRect: NSRect, contentView: NSView, onClose: @escaping () -> Void) {
        self.onClose = onClose
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        self.contentView = contentView
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        delegate = self
    }

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        false
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onClose()
        } else {
            super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        onClose()
    }

    override func close() {
        if managesCursor {
            BackgroundCursor.deactivate()
            managesCursor = false
        }
        super.close()
    }

    func show(near pointer: CGPoint) {
        placementScreen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main
        if let placementScreen {
            setFrameOrigin(
                PopupPositioner.origin(
                    near: pointer,
                    panelSize: frame.size,
                    visibleFrame: placementScreen.visibleFrame
                )
            )
        } else {
            setFrameOrigin(CGPoint(x: pointer.x + 16, y: pointer.y - frame.height - 16))
        }
        managesCursor = true
        BackgroundCursor.activate()
        NSCursor.arrow.set()
        NSCursor.unhide()
        orderFrontRegardless()
    }

    func windowDidResize(_ notification: Notification) {
        guard let placementScreen else { return }
        let origin = PopupPositioner.constrainedOrigin(
            frame.origin, panelSize: frame.size, visibleFrame: placementScreen.visibleFrame
        )
        if origin != frame.origin {
            setFrameOrigin(origin)
        }
    }
}

enum PopupPositioner {
    static func origin(near pointer: CGPoint, panelSize: CGSize, visibleFrame: CGRect) -> CGPoint {
        constrainedOrigin(
            CGPoint(x: pointer.x + 16, y: pointer.y - panelSize.height - 16),
            panelSize: panelSize,
            visibleFrame: visibleFrame
        )
    }

    static func constrainedOrigin(_ origin: CGPoint, panelSize: CGSize, visibleFrame: CGRect) -> CGPoint {
        let padding: CGFloat = 8
        let minimumX = visibleFrame.minX + padding
        let maximumX = max(minimumX, visibleFrame.maxX - panelSize.width - padding)
        let minimumY = visibleFrame.minY + padding
        let maximumY = max(minimumY, visibleFrame.maxY - panelSize.height - padding)
        return CGPoint(
            x: min(max(origin.x, minimumX), maximumX),
            y: min(max(origin.y, minimumY), maximumY)
        )
    }
}
