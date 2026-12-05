import AppKit

@MainActor
final class WelcomeViewController: NSViewController {
    struct Step: Equatable {
        let title: String
        let subtitle: String
        let isEnabled: Bool
    }

    static let steps = [
        Step(
            title: "Set Up Screen Recording",
            subtitle: "Allow Lupka to capture screen pixels for on-device OCR.",
            isEnabled: true
        ),
        Step(
            title: "Set Up Models",
            subtitle: "Not available yet. Connect one or more LLMs.",
            isEnabled: false
        ),
        Step(
            title: "Set Up Translators",
            subtitle: "Not available yet. Combine a name, source and target languages, OCR, and an LLM.",
            isEnabled: false
        ),
        Step(
            title: "Set Up Applications",
            subtitle: "Not available yet. Match apps by title or bundle ID and configure translators, capture, word selection, and context.",
            isEnabled: false
        ),
    ]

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
            wrappingLabelWithString: "Set up screen access to translate words under your pointer. Models, translators, and application-specific settings will be available later."
        )
        subtitle.textColor = .secondaryLabelColor
        subtitle.preferredMaxLayoutWidth = 480

        let stepButtons = Self.steps.enumerated().map { index, step in
            makeStepButton(
                number: index + 1,
                title: step.title,
                subtitle: step.subtitle,
                isEnabled: step.isEnabled,
                action: step.isEnabled ? #selector(selectScreenRecording) : #selector(noAction)
            )
        }

        let stack = NSStackView(views: [title, subtitle] + stepButtons)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        for button in stepButtons {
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
        paragraphStyle.headIndent = 14
        paragraphStyle.firstLineHeadIndent = 14
        paragraphStyle.tailIndent = -14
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
        button.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.06).cgColor
        button.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.12).cgColor
        button.layer?.borderWidth = 1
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
