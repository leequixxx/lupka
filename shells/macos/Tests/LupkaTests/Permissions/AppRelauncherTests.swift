import Foundation
import Testing

@testable import Lupka

@Test
func relauncherWaitsForExitAndReopensExactAppURL() {
    let appURL = URL(fileURLWithPath: "/Applications/Folder With Spaces/Lupka.app")

    let process = AppRelauncher.makeProcess(appURL: appURL, currentProcessIdentifier: 123)

    #expect(process.executableURL?.path == "/bin/sh")
    #expect(process.arguments?.first == "-c")
    #expect(process.arguments?[2] == "lupka-relaunch")
    #expect(process.arguments?[3] == "123")
    #expect(process.arguments?[4] == appURL.path)
    #expect(process.arguments?[1].contains("kill -0 \"$1\"") == true)
    #expect(process.arguments?[1].contains("/usr/bin/open -n \"$2\"") == true)
}
