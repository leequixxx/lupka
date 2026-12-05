import AppKit

@MainActor
final class ScreenRecordingGuideViewController: NSViewController {
    struct Actions {
        let requestAccess: () -> Void
        let resumeLookup: () -> Void
        let relaunch: () -> Void
        let close: () -> Void
        let dragStarted: () -> Void
        let dragEnded: (Bool) -> Void
    }

    private let appURL: URL?
    private let actions: Actions
    private let instructionsLabel = NSTextField(wrappingLabelWithString: "")
    private let arrowImage = NSImageView()
    private lazy var requestButton = makeButton("Request Access", action: #selector(requestAccess))
    private lazy var resumeButton = makeButton("Resume Lookup", action: #selector(resumeLookup))
    private lazy var relaunchButton = makeButton("Relaunch Lupka", action: #selector(relaunch))
    private var dragView: DraggableAppView?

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
        arrowImage.imageScaling = .scaleProportionallyUpOrDown
        arrowImage.translatesAutoresizingMaskIntoConstraints = false
        arrowImage.widthAnchor.constraint(equalToConstant: 28).isActive = true
        arrowImage.heightAnchor.constraint(equalToConstant: 28).isActive = true
        instructionsLabel.preferredMaxLayoutWidth = 420
        instructionsLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        let closeButton = NSButton(title: "×", target: self, action: #selector(close))
        closeButton.font = .systemFont(ofSize: 18, weight: .medium)
        closeButton.isBordered = false
        closeButton.setAccessibilityLabel("Close")
        closeButton.toolTip = "Close"

        let instructionRow = NSStackView(views: [arrowImage, instructionsLabel, closeButton])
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
            self.dragView = dragView
            rows.append(dragView)
        }
        rows.append(requestButton)
        let recoveryRow = NSStackView(views: [resumeButton, relaunchButton])
        recoveryRow.orientation = .horizontal
        recoveryRow.spacing = 8
        rows.append(recoveryRow)

        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        for row in rows {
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
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14),
            root.widthAnchor.constraint(equalToConstant: 540),
        ])
        view = root
    }

    func render(_ model: ScreenRecordingGuideModel) {
        let isGranted = model.state == .granted
        instructionsLabel.stringValue = isGranted ? model.statusText : instructions(for: model)
        instructionsLabel.textColor = isGranted ? .systemGreen : .labelColor
        arrowImage.image = NSImage(
            systemSymbolName: isGranted ? "checkmark.circle.fill" : "arrow.up.circle.fill",
            accessibilityDescription: isGranted ? "Access granted" : "Drag up"
        )
        arrowImage.contentTintColor = isGranted ? .systemGreen : .systemBlue
        dragView?.isHidden = isGranted
        requestButton.isHidden = isGranted || model.hasRequestedAccess
        resumeButton.isHidden = !isGranted
        relaunchButton.isHidden = !isGranted || appURL == nil
    }

    private func instructions(for model: ScreenRecordingGuideModel) -> String {
        if model.hasRequestedAccess {
            return model.statusText
        }
        guard appURL == nil else {
            return model.instructions.steps
        }
        return model.instructions.steps.replacingOccurrences(
            of: " Drag Lupka into the list above.",
            with: ""
        ) + " Drag-and-drop is available in the packaged Lupka.app."
    }

    private func makeButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        return button
    }

    @objc private func requestAccess() { actions.requestAccess() }
    @objc private func resumeLookup() { actions.resumeLookup() }
    @objc private func relaunch() { actions.relaunch() }
    @objc private func close() { actions.close() }
}
