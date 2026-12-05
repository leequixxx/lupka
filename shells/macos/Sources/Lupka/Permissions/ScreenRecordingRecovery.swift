import AppKit

@MainActor
func presentScreenRecordingRecovery(
    canRelaunch: Bool,
    onResume: @escaping () -> Void,
    onRelaunch: @escaping () -> Void
) {
    let alert = NSAlert()
    alert.messageText = "Screen Recording Enabled"
    alert.informativeText = "You can resume the original lookup now. If macOS asks you to quit and reopen, relaunch Lupka first."
    alert.addButton(withTitle: "Resume Lookup")
    if canRelaunch {
        alert.addButton(withTitle: "Relaunch Lupka")
    }
    alert.addButton(withTitle: "Not Now")
    NSApplication.shared.activate(ignoringOtherApps: true)
    let response = alert.runModal()
    if response == .alertFirstButtonReturn {
        onResume()
    } else if canRelaunch && response == .alertSecondButtonReturn {
        onRelaunch()
    }
}
