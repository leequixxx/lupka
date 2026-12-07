import AppKit
import ApplicationServices
import CoreGraphics

@MainActor
final class SystemSettingsWindowLocator {
    private static let authenticationBundleIDs: Set<String> = [
        "com.apple.SecurityAgent",
        "com.apple.LocalAuthentication.UIAgent",
        "com.apple.tcc.AuthorizationPromptService",
    ]
    private static let authenticationOwnerNames: Set<String> = [
        "SecurityAgent",
        "coreautha",
        "CoreAuthUI",
        "AuthorizationPromptService",
    ]

    private let applications: () -> [NSRunningApplication]
    private let windows: () -> [[String: Any]]
    private let primaryScreenHeight: () -> CGFloat
    private var hasIdentifiedRecordingPane = false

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
        let runningApplications = applications()
        guard let application = runningApplications.first(where: {
            $0.bundleIdentifier == "com.apple.systempreferences"
        }), application.isActive else {
            return nil
        }
        let processID = application.processIdentifier
        guard canShowGuide(windowTitle: Self.focusedWindowTitle(processID: processID)) else {
            return nil
        }
        let authenticationPIDs = Set(runningApplications.compactMap { application -> pid_t? in
            guard let bundleID = application.bundleIdentifier,
                  Self.authenticationBundleIDs.contains(bundleID) else { return nil }
            return application.processIdentifier
        })
        return Self.windowFrame(
            windows: windows(),
            processID: processID,
            primaryScreenHeight: primaryScreenHeight(),
            authenticationPIDs: authenticationPIDs
        )
    }

    func canShowGuide(windowTitle: String?) -> Bool {
        guard let windowTitle, !windowTitle.isEmpty else { return true }
        if ScreenRecordingInstructions.settingsPaneTitles.contains(
            ScreenRecordingInstructions.normalizePaneTitle(windowTitle)
        ) {
            hasIdentifiedRecordingPane = true
            return true
        }
        return !hasIdentifiedRecordingPane
    }

    private static func focusedWindowTitle(processID: pid_t) -> String? {
        // Use existing Accessibility access if available. Onboarding never prompts for it.
        guard AXIsProcessTrusted() else { return nil }
        let application = AXUIElementCreateApplication(processID)
        AXUIElementSetMessagingTimeout(application, 0.1)
        var windowValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXFocusedWindowAttribute as CFString, &windowValue) == .success,
              let windowValue, CFGetTypeID(windowValue) == AXUIElementGetTypeID() else { return nil }
        let window = unsafeDowncast(windowValue, to: AXUIElement.self)
        var title: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &title) == .success else {
            return nil
        }
        return title as? String
    }

    static func windowFrame(
        windows: [[String: Any]],
        processID: pid_t,
        primaryScreenHeight: CGFloat,
        authenticationPIDs: Set<pid_t> = []
    ) -> CGRect? {
        let settingsWindow = windows.enumerated().compactMap { index, window -> (Int, CGRect)? in
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == processID,
                  (window[kCGWindowLayer as String] as? NSNumber)?.int32Value == 0,
                  let frame = bounds(of: window), frame.width >= 200, frame.height >= 200 else {
                return nil
            }
            return (index, frame)
        }.max { $0.1.width * $0.1.height < $1.1.width * $1.1.height }

        guard let (index, settingsFrame) = settingsWindow else { return nil }
        // CoreGraphics lists onscreen windows front to back. Settings can remain active
        // while a system agent or a Settings sheet presents an authentication prompt.
        let hasBlockingWindow = windows.prefix(index).contains { window in
            guard let frame = bounds(of: window), frame.width >= 140, frame.height >= 80,
                  (window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue != 0 else {
                return false
            }
            let owner = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
            let ownerName = window[kCGWindowOwnerName as String] as? String
            if owner.map(authenticationPIDs.contains) == true
                || ownerName.map(authenticationOwnerNames.contains) == true {
                return true
            }
            return owner == processID && settingsFrame.contains(frame)
        }
        guard !hasBlockingWindow else { return nil }
        return CGRect(
            x: settingsFrame.minX,
            y: primaryScreenHeight - settingsFrame.maxY,
            width: settingsFrame.width,
            height: settingsFrame.height
        )
    }

    private static func bounds(of window: [String: Any]) -> CGRect? {
        guard let bounds = window[kCGWindowBounds as String] as? [String: Any] else { return nil }
        return CGRect(dictionaryRepresentation: bounds as CFDictionary)
    }
}
