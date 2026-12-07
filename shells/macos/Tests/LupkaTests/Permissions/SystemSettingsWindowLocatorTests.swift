import CoreGraphics
import Foundation
import Testing

@testable import Lupka

@Test @MainActor
func settingsLocatorUsesLargestSettingsWindowAndConvertsCoordinates() {
    let smallBounds = ["X": 10, "Y": 20, "Width": 300, "Height": 300] as CFDictionary
    let mainBounds = ["X": 50, "Y": 100, "Width": 800, "Height": 600] as CFDictionary
    let windows: [[String: Any]] = [
        [
            kCGWindowOwnerPID as String: NSNumber(value: 42),
            kCGWindowLayer as String: NSNumber(value: 0),
            kCGWindowBounds as String: smallBounds,
        ],
        [
            kCGWindowOwnerPID as String: NSNumber(value: 42),
            kCGWindowLayer as String: NSNumber(value: 0),
            kCGWindowBounds as String: mainBounds,
        ],
        [
            kCGWindowOwnerPID as String: NSNumber(value: 99),
            kCGWindowLayer as String: NSNumber(value: 0),
            kCGWindowBounds as String: mainBounds,
        ],
    ]

    let frame = SystemSettingsWindowLocator.windowFrame(
        windows: windows,
        processID: 42,
        primaryScreenHeight: 1_000
    )

    #expect(frame == CGRect(x: 50, y: 300, width: 800, height: 600))
}

@Test @MainActor
func guideHidesOnOtherSettingsPanesAfterIdentifyingRecordingPane() {
    let locator = SystemSettingsWindowLocator()
    let recordingTitle = ScreenRecordingInstructions.current.paneTitle

    #expect(locator.canShowGuide(windowTitle: nil))
    #expect(locator.canShowGuide(windowTitle: "Privacy & Security"))
    #expect(locator.canShowGuide(windowTitle: recordingTitle))
    #expect(!locator.canShowGuide(windowTitle: "Wi-Fi"))
    #expect(locator.canShowGuide(windowTitle: recordingTitle))
    #expect(locator.canShowGuide(windowTitle: nil))
}

@Test @MainActor
func guideRecognizesThePolishSettingsPaneRegardlessOfInterfaceLanguage() {
    let locator = SystemSettingsWindowLocator()
    let title: String
    if #available(macOS 15.0, *) {
        title = "Nagrywanie ekranu i\u{00A0}dźwięku systemowego"
    } else {
        title = "Nagrywanie ekranu"
    }

    #expect(locator.canShowGuide(windowTitle: title))
    #expect(!locator.canShowGuide(windowTitle: "Wi-Fi"))
    #expect(locator.canShowGuide(windowTitle: title))
}

@Test @MainActor
func settingsLocatorSuppressesGuideUntilAuthenticationWindowCloses() {
    let settings = onscreenWindow(pid: 42, name: "System Settings", frame: CGRect(x: 50, y: 100, width: 800, height: 600))
    let promptFrame = CGRect(x: 220, y: 180, width: 380, height: 210)
    let prompts = [
        onscreenWindow(pid: 99, name: "coreautha", frame: promptFrame),
        onscreenWindow(pid: 99, name: "SecurityAgent", frame: promptFrame),
        onscreenWindow(pid: 99, name: "AuthorizationPromptService", frame: promptFrame),
        onscreenWindow(pid: 42, name: "System Settings", frame: promptFrame),
    ]

    for prompt in prompts {
        #expect(SystemSettingsWindowLocator.windowFrame(
            windows: [prompt, settings], processID: 42, primaryScreenHeight: 1_000
        ) == nil)
    }

    let unnamedPrompt = onscreenWindow(pid: 99, name: nil, frame: promptFrame)
    #expect(SystemSettingsWindowLocator.windowFrame(
        windows: [unnamedPrompt, settings], processID: 42, primaryScreenHeight: 1_000, authenticationPIDs: [99]
    ) == nil)
    #expect(SystemSettingsWindowLocator.windowFrame(
        windows: [settings], processID: 42, primaryScreenHeight: 1_000
    ) == CGRect(x: 50, y: 300, width: 800, height: 600))
}

private func onscreenWindow(pid: pid_t, name: String?, frame: CGRect) -> [String: Any] {
    var window: [String: Any] = [
        kCGWindowOwnerPID as String: NSNumber(value: pid),
        kCGWindowLayer as String: NSNumber(value: 0),
        kCGWindowBounds as String: frame.dictionaryRepresentation,
    ]
    window[kCGWindowOwnerName as String] = name
    return window
}
