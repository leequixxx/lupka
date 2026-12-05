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
