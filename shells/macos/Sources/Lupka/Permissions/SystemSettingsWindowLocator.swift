import AppKit
import CoreGraphics

@MainActor
final class SystemSettingsWindowLocator {
    private let applications: () -> [NSRunningApplication]
    private let windows: () -> [[String: Any]]
    private let primaryScreenHeight: () -> CGFloat

    init(
        applications: @escaping () -> [NSRunningApplication] = { NSWorkspace.shared.runningApplications },
        windows: @escaping () -> [[String: Any]] = {
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        },
        primaryScreenHeight: @escaping () -> CGFloat = { NSScreen.screens.first?.frame.height ?? 0 }
    ) {
        self.applications = applications
        self.windows = windows
        self.primaryScreenHeight = primaryScreenHeight
    }

    func windowFrame() -> CGRect? {
        guard let application = applications().first(where: {
            $0.bundleIdentifier == "com.apple.systempreferences"
        }), application.isActive else {
            return nil
        }
        let processID = application.processIdentifier
        return Self.windowFrame(
            windows: windows(),
            processID: processID,
            primaryScreenHeight: primaryScreenHeight()
        )
    }

    static func windowFrame(
        windows: [[String: Any]],
        processID: pid_t,
        primaryScreenHeight: CGFloat
    ) -> CGRect? {
        windows
            .filter { window in
                guard let owner = window[kCGWindowOwnerPID as String] as? NSNumber,
                      let layer = window[kCGWindowLayer as String] as? NSNumber else {
                    return false
                }
                return owner.int32Value == processID && layer.int32Value == 0
            }
            .compactMap { window -> CGRect? in
                guard let bounds = window[kCGWindowBounds as String] as? [String: Any],
                      let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                      frame.width >= 200, frame.height >= 200 else {
                    return nil
                }
                return CGRect(
                    x: frame.minX,
                    y: primaryScreenHeight - frame.maxY,
                    width: frame.width,
                    height: frame.height
                )
            }
            .max { $0.width * $0.height < $1.width * $1.height }
    }
}
