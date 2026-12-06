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
    private var isScreenRecordingGranted: Bool
    private(set) var stepViews: [WelcomeStepView] = []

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
        let appIcon = NSImageView(image: NSApplication.shared.applicationIconImage)
        appIcon.imageScaling = .scaleProportionallyUpOrDown
        appIcon.setAccessibilityElement(false)
        appIcon.translatesAutoresizingMaskIntoConstraints = false
        let header = NSStackView(views: [appIcon, title])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 12

        let subtitle = NSTextField(
            wrappingLabelWithString: "Set up screen access to translate words under your pointer. Models, translators, and application-specific settings will be available later."
        )
        subtitle.textColor = .secondaryLabelColor
        subtitle.preferredMaxLayoutWidth = 480

        stepViews = Self.steps.enumerated().map { index, step in
            let isCompleted = index == 0 && isScreenRecordingGranted
            let isEnabled = step.isEnabled && !isCompleted
            return WelcomeStepView(
                number: index + 1,
                title: step.title,
                subtitle: isCompleted ? "Screen Recording is enabled." : step.subtitle,
                systemImageName: isCompleted ? "checkmark.circle.fill" : step.systemImageName,
                isEnabled: isEnabled,
                isCompleted: isCompleted,
                action: step.isEnabled ? onScreenRecordingSetup : {}
            )
        }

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
        NSLayoutConstraint.activate([
            appIcon.widthAnchor.constraint(equalToConstant: 48),
            appIcon.heightAnchor.constraint(equalToConstant: 48),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -28),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 28),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -28),
            root.widthAnchor.constraint(equalToConstant: 540),
        ])
        view = root
    }

    func updateScreenRecordingAccess(isGranted: Bool) {
        guard isScreenRecordingGranted != isGranted else { return }
        isScreenRecordingGranted = isGranted
        let step = Self.steps[0]
        stepViews.first?.update(
            subtitle: isGranted ? "Screen Recording is enabled." : step.subtitle,
            systemImageName: isGranted ? "checkmark.circle.fill" : step.systemImageName,
            isEnabled: !isGranted,
            isCompleted: isGranted
        )
    }
}
