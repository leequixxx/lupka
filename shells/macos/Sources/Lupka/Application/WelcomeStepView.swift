import AppKit

@MainActor
final class WelcomeStepView: NSView {
    private(set) var isEnabled = false
    let iconView = NSImageView()
    let textLabel = NSTextField(wrappingLabelWithString: "")
    private let number: Int
    private let title: String
    private let action: () -> Void

    init(
        number: Int,
        title: String,
        subtitle: String,
        width: CGFloat,
        systemImageName: String,
        isEnabled: Bool,
        isCompleted: Bool,
        action: @escaping () -> Void
    ) {
        self.number = number
        self.title = title
        self.action = action
        super.init(frame: .zero)
        setAccessibilityRole(.button)
        wantsLayer = true
        layer?.borderWidth = 1
        layer?.cornerRadius = 10
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(greaterThanOrEqualToConstant: 76).isActive = true

        let horizontalInset: CGFloat = 16
        let verticalInset: CGFloat = 12
        let iconSize: CGFloat = 28
        let iconSpacing: CGFloat = 14
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        textLabel.isSelectable = false
        textLabel.translatesAutoresizingMaskIntoConstraints = false
        textLabel.preferredMaxLayoutWidth = width - 2 * horizontalInset - iconSize - iconSpacing
        textLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        addSubview(iconView)
        addSubview(textLabel)
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: horizontalInset),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: iconSize),
            iconView.heightAnchor.constraint(equalToConstant: iconSize),
            textLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: iconSpacing),
            textLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -horizontalInset),
            textLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            textLabel.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: verticalInset),
            textLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -verticalInset),
        ])
        update(
            subtitle: subtitle,
            systemImageName: systemImageName,
            isEnabled: isEnabled,
            isCompleted: isCompleted
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(subtitle: String, systemImageName: String, isEnabled: Bool, isCompleted: Bool) {
        let enabledChanged = self.isEnabled != isEnabled
        self.isEnabled = isEnabled
        if enabledChanged {
            window?.invalidateCursorRects(for: self)
        }
        setAccessibilityEnabled(isEnabled)
        let heading = "\(number). \(title)"
        setAccessibilityLabel(isCompleted ? L10n.format("%@ — enabled", heading) : heading)
        alphaValue = isEnabled || isCompleted ? 1 : 0.55
        layer?.backgroundColor = isCompleted
            ? NSColor.systemGreen.withAlphaComponent(0.12).cgColor
            : NSColor.labelColor.withAlphaComponent(0.06).cgColor
        layer?.borderColor = isCompleted
            ? NSColor.systemGreen.withAlphaComponent(0.45).cgColor
            : NSColor.labelColor.withAlphaComponent(0.12).cgColor
        iconView.image = NSImage(systemSymbolName: systemImageName, accessibilityDescription: title)
        iconView.contentTintColor = isCompleted ? .systemGreen : .labelColor
        textLabel.attributedStringValue = Self.text(
            number: number,
            title: title,
            subtitle: subtitle,
            isCompleted: isCompleted
        )
    }

    override var acceptsFirstResponder: Bool {
        isEnabled
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        if isEnabled {
            addCursorRect(bounds, cursor: .pointingHand)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // The text and icon are decorative. The whole row handles the click.
        super.hitTest(point) == nil ? nil : self
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        if isEnabled && bounds.contains(location) {
            action()
        }
    }

    override func keyDown(with event: NSEvent) {
        if isEnabled && [36, 49].contains(Int(event.keyCode)) {
            action()
        } else {
            super.keyDown(with: event)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        action()
        return true
    }

    private static func text(
        number: Int,
        title: String,
        subtitle: String,
        isCompleted: Bool
    ) -> NSAttributedString {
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
        return text
    }
}
