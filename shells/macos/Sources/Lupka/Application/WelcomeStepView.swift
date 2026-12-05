import AppKit

@MainActor
final class WelcomeStepView: NSView {
    let isEnabled: Bool
    let iconView = NSImageView()
    let textLabel = NSTextField(wrappingLabelWithString: "")
    private let action: () -> Void

    init(
        number: Int,
        title: String,
        subtitle: String,
        systemImageName: String,
        isEnabled: Bool,
        isCompleted: Bool,
        action: @escaping () -> Void
    ) {
        self.isEnabled = isEnabled
        self.action = action
        super.init(frame: .zero)
        setAccessibilityRole(.button)
        setAccessibilityLabel("\(number). \(title)\(isCompleted ? " — enabled" : "")")
        alphaValue = isEnabled || isCompleted ? 1 : 0.55
        wantsLayer = true
        layer?.backgroundColor = isCompleted
            ? NSColor.systemGreen.withAlphaComponent(0.12).cgColor
            : NSColor.labelColor.withAlphaComponent(0.06).cgColor
        layer?.borderColor = isCompleted
            ? NSColor.systemGreen.withAlphaComponent(0.45).cgColor
            : NSColor.labelColor.withAlphaComponent(0.12).cgColor
        layer?.borderWidth = 1
        layer?.cornerRadius = 10
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 76).isActive = true

        iconView.image = NSImage(systemSymbolName: systemImageName, accessibilityDescription: title)
        iconView.contentTintColor = isCompleted ? .systemGreen : .labelColor
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        textLabel.attributedStringValue = Self.text(
            number: number,
            title: title,
            subtitle: subtitle,
            isCompleted: isCompleted
        )
        textLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)
        addSubview(textLabel)
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 28),
            iconView.heightAnchor.constraint(equalToConstant: 28),
            textLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 14),
            textLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            textLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool {
        isEnabled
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
