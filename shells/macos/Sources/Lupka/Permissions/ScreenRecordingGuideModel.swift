import CoreGraphics
import CoreFoundation
import Foundation

struct ScreenRecordingInstructions: Equatable {
    let paneTitle: String

    var steps: String {
        L10n.text(
            "Turn on Lupka in the list or click + to add it. You can also drag Lupka into the list above. Capture runs only for lookup and OCR stays on your Mac."
        )
    }

    var stepsWithoutDrag: String {
        L10n.text(
            "Turn on Lupka in the list or click + to add it. Capture runs only for lookup and OCR stays on your Mac. Drag-and-drop is available in the packaged Lupka.app."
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

    static let settingsPaneTitles: Set<String> = {
        let title = current.paneTitle
        var titles = L10n.languages.map { code, _ in
            L10n.resourceBundle(for: code).localizedString(forKey: title, value: title, table: nil)
        }
        // Settings can run in a different language from Lupka. Use its own pane names when available.
        if #available(macOS 15.4, *),
           let settings = CFBundleCreate(nil, URL(fileURLWithPath:
               "/System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex"
           ) as CFURL) {
            let key = "SCREEN_CAPTURE_HEADER" as CFString
            let languages = CFBundleCopyBundleLocalizations(settings) as? [String] ?? []
            titles += languages.compactMap { language in
                CFBundleCopyLocalizedStringForLocalizations(
                    settings, key, title as CFString, nil, [language] as CFArray
                ) as String?
            }
        }
        return Set(titles.map(normalizePaneTitle))
    }()

    static func normalizePaneTitle(_ title: String) -> String {
        title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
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
