import CoreGraphics
import Foundation

struct ScreenRecordingInstructions: Equatable {
    let paneTitle: String
    let steps: String

    static var current: ScreenRecordingInstructions {
        if #available(macOS 15.0, *) {
            return instructions(majorVersion: 15)
        }
        return instructions(majorVersion: 14)
    }

    static func instructions(majorVersion: Int) -> ScreenRecordingInstructions {
        let paneTitle = majorVersion >= 15 ? "Screen & System Audio Recording" : "Screen Recording"
        return ScreenRecordingInstructions(
            paneTitle: paneTitle,
            steps: "Turn on Lupka in \(paneTitle) or use Add (+). Drag Lupka into the list above. Capture runs only for lookup and OCR stays on your Mac."
        )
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
    private(set) var hasRequestedAccess = false

    init(
        permission: ScreenCapturePermission,
        instructions: ScreenRecordingInstructions = .current
    ) {
        self.permission = permission
        self.instructions = instructions
    }

    var statusText: String {
        switch state {
        case .required where hasRequestedAccess:
            return "Screen Recording is still off. Turn on Lupka or drag it into the list, then return here."
        case .required:
            return "Nothing has been captured yet. Turn on Lupka or drag it into the list to continue."
        case .granted:
            return "Screen Recording is on. Resume the lookup, or relaunch Lupka if macOS asks you to quit and reopen."
        }
    }

    func recheckAccess() {
        state = permission.preflight() ? .granted : .required
    }

    func requestAccess() {
        hasRequestedAccess = true
        state = permission.request() ? .granted : .required
    }
}
