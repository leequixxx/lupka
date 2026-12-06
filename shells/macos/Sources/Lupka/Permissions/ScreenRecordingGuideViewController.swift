import AppKit

@MainActor
final class ScreenRecordingGuideViewController: NSViewController {
    struct Actions {
        let close: () -> Void
        let dragStarted: () -> Void
        let dragEnded: (Bool) -> Void
    }

    private let appURL: URL?
    private let actions: Actions
    private let instructionsLabel = NSTextField(wrappingLabelWithString: "")
    private let arrowImage = NSImageView()
    private let closeButton = NSButton()
    private var widthConstraint: NSLayoutConstraint!

    init(appURL: URL?, actions: Actions) {
        self.appURL = appURL
        self.actions = actions
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        arrowImage.image = NSImage(systemSymbolName: "arrow.up.circle.fill", accessibilityDescription: "Drag up")
        arrowImage.contentTintColor = .systemBlue
        arrowImage.imageScaling = .scaleProportionallyUpOrDown
        arrowImage.translatesAutoresizingMaskIntoConstraints = false
        arrowImage.widthAnchor.constraint(equalToConstant: 28).isActive = true
        arrowImage.heightAnchor.constraint(equalToConstant: 28).isActive = true
        instructionsLabel.isSelectable = false
        instructionsLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        closeButton.title = "×"
        closeButton.target = self
        closeButton.action = #selector(close)
        closeButton.font = .systemFont(ofSize: 18, weight: .medium)
        closeButton.isBordered = false
        closeButton.setAccessibilityLabel("Close")
        closeButton.toolTip = "Close"
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        let instructionRow = NSStackView(views: [arrowImage, instructionsLabel])
        instructionRow.orientation = .horizontal
        instructionRow.spacing = 12
        instructionRow.alignment = .centerY
        var rows: [NSView] = [instructionRow]
        if let appURL {
            let dragView = DraggableAppView(
                appURL: appURL,
                onDragStart: actions.dragStarted,
                onDragEnd: actions.dragEnded
            )
            rows.append(dragView)
        }

        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        for row in rows.dropFirst() {
            row.leadingAnchor.constraint(equalTo: stack.leadingAnchor).isActive = true
            row.trailingAnchor.constraint(equalTo: stack.trailingAnchor).isActive = true
        }

        let root = NSVisualEffectView()
        root.material = .popover
        root.blendingMode = .withinWindow
        root.state = .active
        root.wantsLayer = true
        root.layer?.cornerRadius = 12
        root.layer?.masksToBounds = true
        root.addSubview(stack)
        root.addSubview(closeButton)
        widthConstraint = root.widthAnchor.constraint(equalToConstant: 540)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14),
            instructionRow.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -8),
            closeButton.topAnchor.constraint(equalTo: root.topAnchor, constant: 8),
            closeButton.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -8),
            closeButton.widthAnchor.constraint(equalToConstant: 24),
            closeButton.heightAnchor.constraint(equalToConstant: 24),
            widthConstraint,
        ])
        view = root
    }

    func render(_ model: ScreenRecordingGuideModel) {
        _ = view
        instructionsLabel.stringValue = instructions(for: model)
    }

    func fittingSize(forWidth width: CGFloat) -> NSSize {
        _ = view
        widthConstraint.constant = width
        // Account for the margins, arrow, and close button beside the label.
        instructionsLabel.preferredMaxLayoutWidth = width - 96
        return view.fittingSize
    }

    private func instructions(for model: ScreenRecordingGuideModel) -> String {
        guard appURL == nil else {
            return model.instructions.steps
        }
        return model.instructions.steps.replacingOccurrences(
            of: " Drag Lupka into the list above.",
            with: ""
        ) + " Drag-and-drop is available in the packaged Lupka.app."
    }

    @objc private func close() { actions.close() }
}
