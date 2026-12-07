import AppKit

@MainActor
final class WelcomeViewController: NSViewController {
    private static let width: CGFloat = 540
    private static let inset: CGFloat = 28
    static var contentWidth: CGFloat { width - 2 * inset }

    struct Step: Equatable {
        let title: String
        let subtitle: String
        let systemImageName: String
        let isEnabled: Bool
    }

    static var steps: [Step] {
        [
            Step(
                title: L10n.text("Set Up Screen Recording"),
                subtitle: L10n.text("Allow Lupka to capture screen pixels for on-device OCR."),
                systemImageName: "display",
                isEnabled: true
            ),
            Step(
                title: L10n.text("Set Up Models"),
                subtitle: L10n.text("Not available yet. Connect one or more LLMs."),
                systemImageName: "cpu",
                isEnabled: false
            ),
            Step(
                title: L10n.text("Set Up Translators"),
                subtitle: L10n.text("Not available yet. Combine a name, source and target languages, OCR, and an LLM."),
                systemImageName: "arrow.left.arrow.right",
                isEnabled: false
            ),
            Step(
                title: L10n.text("Set Up Applications"),
                subtitle: L10n.text("Not available yet. Match apps by title or bundle ID and configure translators, capture, word selection, and context."),
                systemImageName: "square.grid.2x2",
                isEnabled: false
            ),
        ]
    }

    private let onScreenRecordingSetup: () -> Void
    private let onLanguageChange: () -> Void
    private var isScreenRecordingGranted: Bool
    private(set) var stepViews: [WelcomeStepView] = []
    private(set) lazy var languagePicker = makeLanguagePicker()

    init(
        onScreenRecordingSetup: @escaping () -> Void,
        isScreenRecordingGranted: Bool = false,
        onLanguageChange: @escaping () -> Void = {}
    ) {
        self.onScreenRecordingSetup = onScreenRecordingSetup
        self.isScreenRecordingGranted = isScreenRecordingGranted
        self.onLanguageChange = onLanguageChange
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let title = NSTextField(labelWithString: L10n.text("Welcome to Lupka"))
        title.font = .systemFont(ofSize: 28, weight: .bold)
        let appIcon = NSImageView(image: NSApplication.shared.applicationIconImage)
        appIcon.imageScaling = .scaleProportionallyUpOrDown
        appIcon.setAccessibilityElement(false)
        appIcon.translatesAutoresizingMaskIntoConstraints = false
        let header = NSStackView(views: [appIcon, title])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 12

        let subtitle = NSTextField(
            wrappingLabelWithString: L10n.text("Set up screen access to translate words under your pointer. Models, translators, and application-specific settings will be available later.")
        )
        subtitle.textColor = .secondaryLabelColor
        subtitle.preferredMaxLayoutWidth = Self.contentWidth

        stepViews = Self.steps.enumerated().map { index, step in
            let isCompleted = index == 0 && isScreenRecordingGranted
            let isEnabled = step.isEnabled && !isCompleted
            return WelcomeStepView(
                number: index + 1,
                title: step.title,
                subtitle: isCompleted ? L10n.text("Screen Recording is enabled.") : step.subtitle,
                width: Self.contentWidth,
                systemImageName: isCompleted ? "checkmark.circle.fill" : step.systemImageName,
                isEnabled: isEnabled,
                isCompleted: isCompleted,
                action: step.isEnabled ? onScreenRecordingSetup : {}
            )
        }

        let languageLabel = NSTextField(labelWithString: L10n.text("Interface language"))
        languageLabel.textColor = .secondaryLabelColor
        let footer = NSStackView(views: [languageLabel, languagePicker])
        footer.alignment = .centerY
        footer.spacing = 8

        let stack = NSStackView(views: [header, subtitle] + stepViews)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        for step in stepViews {
            step.leadingAnchor.constraint(equalTo: stack.leadingAnchor).isActive = true
            step.trailingAnchor.constraint(equalTo: stack.trailingAnchor).isActive = true
        }

        let root = NSView()
        root.addSubview(stack)
        root.addSubview(footer)
        footer.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            appIcon.widthAnchor.constraint(equalToConstant: 48),
            appIcon.heightAnchor.constraint(equalToConstant: 48),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: Self.inset),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -Self.inset),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: Self.inset),
            footer.topAnchor.constraint(equalTo: stack.bottomAnchor, constant: 16),
            footer.leadingAnchor.constraint(greaterThanOrEqualTo: stack.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: stack.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -Self.inset),
            root.widthAnchor.constraint(equalToConstant: Self.width),
        ])
        view = root
    }

    private func makeLanguagePicker() -> NSPopUpButton {
        let picker = NSPopUpButton(frame: .zero, pullsDown: false)
        picker.setAccessibilityLabel(L10n.text("Interface language"))
        picker.addItem(withTitle: L10n.text("System Default"))
        for (code, name) in L10n.languages {
            picker.addItem(withTitle: name)
            picker.lastItem?.representedObject = code
        }
        let preferredLanguage = UserDefaults.standard.string(forKey: L10n.languagePreference)
        picker.select(picker.itemArray.first { ($0.representedObject as? String) == preferredLanguage } ?? picker.item(at: 0))
        picker.target = self
        picker.action = #selector(selectLanguage(_:))
        return picker
    }

    @objc private func selectLanguage(_ sender: NSPopUpButton) {
        let language = sender.selectedItem?.representedObject as? String
        guard language != UserDefaults.standard.string(forKey: L10n.languagePreference) else { return }
        UserDefaults.standard.set(language, forKey: L10n.languagePreference)
        onLanguageChange()
    }

    func updateScreenRecordingAccess(isGranted: Bool) {
        guard isScreenRecordingGranted != isGranted else { return }
        isScreenRecordingGranted = isGranted
        let step = Self.steps[0]
        stepViews.first?.update(
            subtitle: isGranted ? L10n.text("Screen Recording is enabled.") : step.subtitle,
            systemImageName: isGranted ? "checkmark.circle.fill" : step.systemImageName,
            isEnabled: !isGranted,
            isCompleted: isGranted
        )
    }
}
