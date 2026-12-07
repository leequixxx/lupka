import AppKit

@MainActor
final class DraggableAppView: NSView, NSDraggingSource {
    private let appURL: URL
    private let onDragStart: () -> Void
    private let onDragEnd: (Bool) -> Void

    init(
        appURL: URL,
        onDragStart: @escaping () -> Void = {},
        onDragEnd: @escaping (Bool) -> Void = { _ in }
    ) {
        self.appURL = appURL
        self.onDragStart = onDragStart
        self.onDragEnd = onDragEnd
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        layer?.borderColor = NSColor.separatorColor.cgColor
        layer?.borderWidth = 1
        layer?.cornerRadius = 8
        setAccessibilityRole(.button)
        setAccessibilityLabel(L10n.format("Drag %@ into the privacy list", appURL.lastPathComponent))
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved],
            owner: self,
            userInfo: nil
        ))

        let imageView = NSImageView()
        imageView.image = NSWorkspace.shared.icon(forFile: appURL.path)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: L10n.format("Drag %@ into the privacy list", appURL.lastPathComponent))
        label.lineBreakMode = .byTruncatingMiddle

        let stack = NSStackView(views: [imageView, label])
        stack.orientation = .horizontal
        stack.spacing = 12
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalToConstant: 40),
            imageView.heightAnchor.constraint(equalToConstant: 40),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseEntered(with event: NSEvent) {
        (window as? ScreenRecordingGuidePanel)?.showDragCursor()
    }

    override func mouseMoved(with event: NSEvent) {
        (window as? ScreenRecordingGuidePanel)?.showDragCursor()
    }

    override func mouseExited(with event: NSEvent) {
        (window as? ScreenRecordingGuidePanel)?.clearDragCursor()
    }

    override func mouseDragged(with event: NSEvent) {
        let item = Self.makeDraggingItem(appURL: appURL, frame: bounds)
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.draggingFormation = .none
        onDragStart()
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        NSCursor.closedHand.set()
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDragEnd(operation == .copy)
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    static func pasteboardWriter(appURL: URL) -> any NSPasteboardWriting {
        appURL as NSURL
    }

    static func makeDraggingItem(appURL: URL, frame: CGRect) -> NSDraggingItem {
        let item = NSDraggingItem(pasteboardWriter: pasteboardWriter(appURL: appURL))
        let icon = NSWorkspace.shared.icon(forFile: appURL.path)
        icon.size = CGSize(width: 40, height: 40)
        let draggingFrame = CGRect(x: frame.midX - 20, y: frame.midY - 20, width: 40, height: 40)
        item.setDraggingFrame(draggingFrame, contents: icon)
        return item
    }
}
