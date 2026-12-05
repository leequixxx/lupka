import AppKit

@MainActor
final class ScreenRecordingGuideViewController: NSViewController {
    struct Actions {
        let requestAccess: () -> Void
        let openSettings: () -> Void
        let resumeLookup: () -> Void
        let relaunch: () -> Void
        let close: () -> Void
    }

    private let appURL: URL?
    private let actions: Actions
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let instructionsLabel = NSTextField(wrappingLabelWithString: "")
    private lazy var requestButton = makeButton("Request Screen Recording Access", action: #selector(requestAccess))
    private lazy var settingsButton = makeButton("Open Privacy Settings", action: #selector(openSettings))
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
        let title = NSTextField(labelWithString: "Allow Lupka to See the Screen")
        title.font = .systemFont(ofSize: 18, weight: .semibold)
        let explanation = NSTextField(
            wrappingLabelWithString: "Lupka captures screen pixels only when you start a lookup. On-device OCR reads the word and its context; screenshots are not sent to the translation provider."
        )
        explanation.textColor = .secondaryLabelColor

        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        instructionsLabel.textColor = .secondaryLabelColor
        for label in [explanation, statusLabel, instructionsLabel] {
            label.preferredMaxLayoutWidth = 340
            label.setContentCompressionResistancePriority(.required, for: .vertical)
        }

        var setupViews: [NSView] = [explanation, statusLabel, instructionsLabel]
        if let appURL {
            let dragView = DraggableAppView(appURL: appURL)
            self.dragView = dragView
            setupViews.append(dragView)
        }
        let requestRow = NSStackView(views: [requestButton, settingsButton])
        requestRow.orientation = .horizontal
        requestRow.spacing = 8
        let recoveryRow = NSStackView(views: [resumeButton, relaunchButton])
        recoveryRow.orientation = .horizontal
        recoveryRow.spacing = 8
        let closeButton = makeButton("Close", action: #selector(close))
        let closeRow = NSStackView(views: [NSView(), closeButton])
        closeRow.orientation = .horizontal

        let stack = NSStackView(views: [title] + setupViews + [requestRow, recoveryRow, closeRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        for view in setupViews + [requestRow, recoveryRow, closeRow] {
            view.leadingAnchor.constraint(equalTo: stack.leadingAnchor).isActive = true
            view.trailingAnchor.constraint(equalTo: stack.trailingAnchor).isActive = true
        }

        let root = NSView()
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20),
            root.widthAnchor.constraint(equalToConstant: 380),
        ])
        view = root
    }

    func render(_ model: ScreenRecordingGuideModel) {
        statusLabel.stringValue = model.statusText
        statusLabel.textColor = model.state == .granted ? .systemGreen : .secondaryLabelColor
        instructionsLabel.stringValue = instructions(for: model)
        instructionsLabel.isHidden = model.state == .granted
        dragView?.isHidden = model.state == .granted
        requestButton.isHidden = model.state == .granted
        settingsButton.isHidden = model.state == .granted
        resumeButton.isHidden = model.state != .granted
        relaunchButton.isHidden = model.state != .granted || appURL == nil
    }

    private func instructions(for model: ScreenRecordingGuideModel) -> String {
        guard appURL == nil else {
            return model.instructions.steps
        }
        return model.instructions.steps.replacingOccurrences(
            of: " You can also drag the app below into the list.",
            with: ""
        ) + " Drag-and-drop is available when running the packaged Lupka.app."
    }

    private func makeButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        return button
    }

    @objc private func requestAccess() { actions.requestAccess() }
    @objc private func openSettings() { actions.openSettings() }
    @objc private func resumeLookup() { actions.resumeLookup() }
    @objc private func relaunch() { actions.relaunch() }
    @objc private func close() { actions.close() }
}
