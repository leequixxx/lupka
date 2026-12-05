import AppKit

@MainActor
final class WelcomeViewController: NSViewController {
    private let onScreenRecordingSetup: () -> Void

    init(onScreenRecordingSetup: @escaping () -> Void) {
        self.onScreenRecordingSetup = onScreenRecordingSetup
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let title = NSTextField(labelWithString: "Welcome to Lupka")
        title.font = .systemFont(ofSize: 28, weight: .bold)
        let subtitle = NSTextField(
            wrappingLabelWithString: "Set up screen access to translate words under your pointer. Models and application-specific settings will be available later."
        )
        subtitle.textColor = .secondaryLabelColor
        subtitle.preferredMaxLayoutWidth = 480

        let screenRecording = makeStepButton(
            number: 1,
            title: "Set Up Screen Recording",
            subtitle: "Allow Lupka to capture screen pixels for on-device OCR.",
            isEnabled: true,
            action: #selector(selectScreenRecording)
        )
        let models = makeStepButton(
            number: 2,
            title: "Set Up Models",
            subtitle: "Not available yet.",
            isEnabled: false
        )
        let applications = makeStepButton(
            number: 3,
            title: "Set Up Applications",
            subtitle: "Not available yet.",
            isEnabled: false
        )

        let stack = NSStackView(views: [title, subtitle, screenRecording, models, applications])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        for button in [screenRecording, models, applications] {
            button.leadingAnchor.constraint(equalTo: stack.leadingAnchor).isActive = true
            button.trailingAnchor.constraint(equalTo: stack.trailingAnchor).isActive = true
        }

        let root = NSView()
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -28),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 28),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -28),
            root.widthAnchor.constraint(equalToConstant: 540),
        ])
        view = root
    }

    private func makeStepButton(
        number: Int,
        title: String,
        subtitle: String,
        isEnabled: Bool,
        action: Selector = #selector(noAction)
    ) -> NSButton {
        let button = NSButton(title: "", target: self, action: action)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .left
        paragraphStyle.lineSpacing = 5
        let text = NSMutableAttributedString(
            string: "\(number). \(title)\n",
            attributes: [
                .font: NSFont.systemFont(ofSize: 17, weight: .semibold),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraphStyle,
            ]
        )
        text.append(NSAttributedString(
            string: subtitle,
            attributes: [
                .font: NSFont.systemFont(ofSize: 13),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: paragraphStyle,
            ]
        ))
        button.attributedTitle = text
        button.cell?.alignment = .left
        button.cell?.wraps = true
        button.isBordered = false
        button.isEnabled = isEnabled
        button.alphaValue = isEnabled ? 1 : 0.55
        button.wantsLayer = true
        button.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        button.layer?.cornerRadius = 10
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 76).isActive = true
        button.setAccessibilityLabel("\(number). \(title)")
        return button
    }

    @objc private func selectScreenRecording() {
        onScreenRecordingSetup()
    }

    @objc private func noAction() {}
}
