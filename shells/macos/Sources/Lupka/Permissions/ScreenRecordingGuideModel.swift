import CoreGraphics
import Foundation

struct ScreenRecordingInstructions: Equatable {
    let paneTitle: String

    var steps: String {
        L10n.format(
            "Turn on Lupka in %@ or use Add (+). Drag Lupka into the list above. Capture runs only for lookup and OCR stays on your Mac.",
            L10n.text(paneTitle)
        )
    }

    var stepsWithoutDrag: String {
        L10n.format(
            "Turn on Lupka in %@ or use Add (+). Capture runs only for lookup and OCR stays on your Mac. Drag-and-drop is available in the packaged Lupka.app.",
            L10n.text(paneTitle)
        )
    }

    static var current: ScreenRecordingInstructions {
        if #available(macOS 15.0, *) {
            return instructions(majorVersion: 15)
        }
        return instructions(majorVersion: 14)
    }

    static func instructions(majorVersion: Int) -> ScreenRecordingInstructions {
        let paneTitle = majorVersion >= 15 ? "Screen & System Audio Recording" : "Screen Recording"
        return ScreenRecordingInstructions(paneTitle: paneTitle)
    }
}

enum ScreenRecordingAccessState: Equatable {
    case required
    case granted
}

@MainActor
final class ScreenRecordingGuideModel {
    static let privacySettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
    )!

    let instructions: ScreenRecordingInstructions
    private let permission: ScreenCapturePermission
    private(set) var state: ScreenRecordingAccessState = .required

    init(
        permission: ScreenCapturePermission,
        instructions: ScreenRecordingInstructions = .current
    ) {
        self.permission = permission
        self.instructions = instructions
    }

    func recheckAccess() {
        state = permission.hasAccess() ? .granted : .required
    }
}
