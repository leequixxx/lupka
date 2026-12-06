import AppKit

final class PopupPanel: NSPanel {
    private let onClose: () -> Void
    private var managesCursor = false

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
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main {
            setFrameOrigin(
                PopupPositioner.origin(
                    near: pointer,
                    panelSize: frame.size,
                    visibleFrame: screen.visibleFrame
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
}

enum PopupPositioner {
    static func origin(near pointer: CGPoint, panelSize: CGSize, visibleFrame: CGRect) -> CGPoint {
        let padding: CGFloat = 8
        let minimumX = visibleFrame.minX + padding
        let maximumX = max(minimumX, visibleFrame.maxX - panelSize.width - padding)
        let minimumY = visibleFrame.minY + padding
        let maximumY = max(minimumY, visibleFrame.maxY - panelSize.height - padding)
        return CGPoint(
            x: min(max(pointer.x + 16, minimumX), maximumX),
            y: min(max(pointer.y - panelSize.height - 16, minimumY), maximumY)
        )
    }
}
