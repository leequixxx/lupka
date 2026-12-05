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
            steps: "In \(paneTitle), turn on Lupka. If it is not listed, click Add (+) and select Lupka. You can also drag the app below into the list."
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
            return "Screen Recording is still off. Turn on Lupka in Privacy & Security, then return to this window."
        case .required:
            return "Nothing has been captured yet. Request access to continue with your first lookup."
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
