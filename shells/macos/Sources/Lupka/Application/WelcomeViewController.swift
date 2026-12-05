import AppKit

@MainActor
final class WelcomeViewController: NSViewController {
    struct Step: Equatable {
        let title: String
        let subtitle: String
        let systemImageName: String
        let isEnabled: Bool
    }

    static let steps = [
        Step(
            title: "Set Up Screen Recording",
            subtitle: "Allow Lupka to capture screen pixels for on-device OCR.",
            systemImageName: "display",
            isEnabled: true
        ),
        Step(
            title: "Set Up Models",
            subtitle: "Not available yet. Connect one or more LLMs.",
            systemImageName: "cpu",
            isEnabled: false
        ),
        Step(
            title: "Set Up Translators",
            subtitle: "Not available yet. Combine a name, source and target languages, OCR, and an LLM.",
            systemImageName: "arrow.left.arrow.right",
            isEnabled: false
        ),
        Step(
            title: "Set Up Applications",
            subtitle: "Not available yet. Match apps by title or bundle ID and configure translators, capture, word selection, and context.",
            systemImageName: "square.grid.2x2",
            isEnabled: false
        ),
    ]

    private let onScreenRecordingSetup: () -> Void
    private let isScreenRecordingGranted: Bool
    private(set) var stepButtons: [NSButton] = []

    init(
        onScreenRecordingSetup: @escaping () -> Void,
        isScreenRecordingGranted: Bool = false
    ) {
        self.onScreenRecordingSetup = onScreenRecordingSetup
        self.isScreenRecordingGranted = isScreenRecordingGranted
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

        stepButtons = Self.steps.enumerated().map { index, step in
            let isCompleted = index == 0 && isScreenRecordingGranted
            let isEnabled = step.isEnabled && !isCompleted
            return makeStepButton(
                number: index + 1,
                title: step.title,
                subtitle: isCompleted ? "Screen Recording is enabled." : step.subtitle,
                systemImageName: isCompleted ? "checkmark.circle.fill" : step.systemImageName,
                isEnabled: isEnabled,
                isCompleted: isCompleted,
                action: isEnabled ? #selector(selectScreenRecording) : #selector(noAction)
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
        systemImageName: String,
        isEnabled: Bool,
        isCompleted: Bool,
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
                .foregroundColor: isCompleted ? NSColor.systemGreen : NSColor.labelColor,
                .paragraphStyle: paragraphStyle,
            ]
        )
        text.append(NSAttributedString(
            string: subtitle,
            attributes: [
                .font: NSFont.systemFont(ofSize: 13),
                .foregroundColor: isCompleted ? NSColor.systemGreen : NSColor.secondaryLabelColor,
                .paragraphStyle: paragraphStyle,
            ]
        ))
        let imageView = NSImageView()
        imageView.image = NSImage(systemSymbolName: systemImageName, accessibilityDescription: title)
        imageView.contentTintColor = isCompleted ? .systemGreen : .labelColor
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.translatesAutoresizingMaskIntoConstraints = false
        let textLabel = NSTextField(wrappingLabelWithString: "")
        textLabel.attributedStringValue = text
        textLabel.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(imageView)
        button.addSubview(textLabel)
        button.contentTintColor = isCompleted ? .systemGreen : .labelColor
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 16),
            imageView.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 28),
            imageView.heightAnchor.constraint(equalToConstant: 28),
            textLabel.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 14),
            textLabel.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -16),
            textLabel.centerYAnchor.constraint(equalTo: button.centerYAnchor),
        ])
        button.cell?.alignment = .left
        button.cell?.wraps = true
        button.isBordered = false
        button.isEnabled = isEnabled
        button.alphaValue = isEnabled || isCompleted ? 1 : 0.55
        button.wantsLayer = true
        button.layer?.backgroundColor = isCompleted
            ? NSColor.systemGreen.withAlphaComponent(0.12).cgColor
            : NSColor.labelColor.withAlphaComponent(0.06).cgColor
        button.layer?.borderColor = isCompleted
            ? NSColor.systemGreen.withAlphaComponent(0.45).cgColor
            : NSColor.labelColor.withAlphaComponent(0.12).cgColor
        button.layer?.borderWidth = 1
        button.layer?.cornerRadius = 10
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 76).isActive = true
        button.setAccessibilityLabel("\(number). \(title)\(isCompleted ? " — enabled" : "")")
        return button
    }

    @objc private func selectScreenRecording() {
        onScreenRecordingSetup()
    }

    @objc private func noAction() {}
}
