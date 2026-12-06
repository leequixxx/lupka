import AppKit
import Testing

@testable import Lupka

private let testSettingsFrame = CGRect(x: 100, y: 200, width: 800, height: 600)

@Test @MainActor
func guideTracksSettingsVisibilityWithoutPollingScreenRecordingAccess() async throws {
    var settingsFrame: CGRect?
    var settingsCount = 0
    var permissionChecks = 0
    let controller = makeGuide(
        isGranted: {
            permissionChecks += 1
            return false
        },
        settingsFrameProvider: { settingsFrame },
        settingsOpener: { _ in
            settingsCount += 1
            return true
        }
    )
    defer { controller.close() }

    controller.show()
    #expect(settingsCount == 1)
    #expect(controller.isVisible == false)

    settingsFrame = testSettingsFrame
    let deadline = ContinuousClock.now + .seconds(3)
    while !controller.isVisible && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(50))
    }
    #expect(controller.isVisible)
    #expect(permissionChecks == 1)

    settingsFrame = nil
    controller.applicationDidBecomeActive()
    #expect(controller.isVisible == false)
}

@Test @MainActor
func explicitSetupStillOpensSettingsWithAPositivePreflight() {
    var openedURLs: [URL] = []
    let controller = makeGuide(
        isGranted: { true },
        settingsOpener: { url in
            openedURLs.append(url)
            return true
        }
    )
    defer { controller.close() }

    controller.show()

    #expect(openedURLs == [ScreenRecordingGuideModel.privacySettingsURL])
}

@Test @MainActor
func resizingSettingsKeepsGuideVisible() {
    var settingsFrame = testSettingsFrame
    let controller = makeGuide(settingsFrameProvider: { settingsFrame })
    controller.show()
    defer { controller.close() }
    #expect(controller.isVisible)

    settingsFrame = testSettingsFrame.insetBy(dx: 60, dy: 20)
    controller.applicationDidBecomeActive()
    #expect(controller.isVisible)
}

@Test @MainActor
func grantClosesAttachedGuide() {
    var isGranted = false
    let controller = makeGuide(isGranted: { isGranted })
    defer { controller.close() }
    controller.show()
    #expect(controller.isVisible)

    isGranted = true
    controller.applicationDidBecomeActive()

    #expect(controller.isVisible == false)
}

@Test @MainActor
func clickingSettingsRechecksAccessWithoutSwitchingApps() async throws {
    var isGranted = false
    let controller = makeGuide(isGranted: { isGranted })
    controller.show()
    defer { controller.close() }
    #expect(controller.isVisible)

    let screen = try #require(NSScreen.screens.first)
    let quartzClick = try #require(CGEvent(
        mouseEventSource: nil,
        mouseType: .leftMouseDown,
        mouseCursorPosition: CGPoint(
            x: testSettingsFrame.midX,
            y: screen.frame.height - testSettingsFrame.midY
        ),
        mouseButton: .left
    ))
    let event = try #require(NSEvent(cgEvent: quartzClick))
    controller.settingsMouseDown(event)
    #expect(controller.isVisible)
    isGranted = true

    let deadline = ContinuousClock.now + .seconds(3)
    while controller.isVisible && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(50))
    }
    #expect(!controller.isVisible)
}

@Test @MainActor
func guideStaysHiddenWhileDraggingAndCompletesWhenAccessIsGranted() {
    var isGranted = false
    let controller = makeGuide(isGranted: { isGranted })
    defer { controller.close() }
    controller.show()

    controller.hideForDrag()
    controller.applicationDidBecomeActive()
    #expect(controller.isVisible == false)

    controller.dragDidEnd(copied: false)
    #expect(controller.isVisible)

    controller.hideForDrag()
    controller.dragDidEnd(copied: true)
    controller.applicationDidBecomeActive()
    #expect(controller.isVisible == false)

    isGranted = true
    controller.applicationDidBecomeActive()
    #expect(controller.isVisible == false)
}

@Test(arguments: [false, true]) @MainActor
func dropWithoutScreenRecordingAccessRestoresGuide(leftSettings: Bool) async throws {
    var settingsFrame: CGRect? = testSettingsFrame
    let controller = makeGuide(settingsFrameProvider: { settingsFrame })
    controller.show()
    defer { controller.close() }

    controller.hideForDrag()
    settingsFrame = leftSettings ? nil : testSettingsFrame
    controller.dragDidEnd(copied: true)
    #expect(!controller.isVisible)

    settingsFrame = testSettingsFrame
    let deadline = ContinuousClock.now + .seconds(3)
    while !controller.isVisible && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(50))
    }

    #expect(controller.isVisible)
}

@Test @MainActor
func guideStaysHiddenUntilAccessIsGrantedAfterAuthentication() async throws {
    var settingsFrame: CGRect? = testSettingsFrame
    var isGranted = false
    let controller = makeGuide(
        isGranted: { isGranted },
        settingsFrameProvider: { settingsFrame }
    )
    controller.show()
    defer { controller.close() }

    controller.hideForDrag()
    settingsFrame = nil
    controller.dragDidEnd(copied: true)
    try await Task.sleep(for: .milliseconds(1_100))
    controller.applicationDidBecomeActive()

    settingsFrame = testSettingsFrame
    controller.applicationDidBecomeActive()
    #expect(!controller.isVisible)

    isGranted = true
    controller.applicationDidBecomeActive()
    #expect(!controller.isVisible)
    isGranted = false
    controller.applicationDidBecomeActive()
    #expect(!controller.isVisible)
}

@Test
func guideAlignsWithSettingsContentArea() {
    let pane = ScreenRecordingGuidePositioner.contentFrame(in: testSettingsFrame)
    let origin = ScreenRecordingGuidePositioner.origin(
        windowSize: CGSize(width: pane.width, height: 140),
        settingsFrame: pane,
        visibleFrame: CGRect(x: 0, y: 0, width: 1_000, height: 800)
    )

    #expect(pane.maxX == testSettingsFrame.maxX)
    #expect(origin.x == 332)
    #expect(origin.y == 48)
}

@Test @MainActor
func guideCloseButtonFitsInTheTopRightCorner() throws {
    let controller = ScreenRecordingGuideViewController(
        appURL: URL(fileURLWithPath: "/Applications/Lupka.app"),
        actions: .init(close: {}, dragStarted: {}, dragEnded: { _ in })
    )
    controller.render(ScreenRecordingGuideModel(permission: ScreenCapturePermission(preflight: { false })))
    let view = controller.view
    view.frame.size = controller.fittingSize(forWidth: 508)
    view.layoutSubtreeIfNeeded()

    let closeButton = try #require(view.subviews.compactMap { $0 as? NSButton }.first)
    #expect(view.bounds.width == 508)
    #expect(view.bounds.maxX - closeButton.frame.maxX == 8)
    #expect(view.bounds.maxY - closeButton.frame.maxY == 8)
}

@Test
func guideStaysAboveDockWhenThereIsLittleRoomBelowSettings() {
    let size = CGSize(width: 380, height: 140)
    let visibleFrame = CGRect(x: 0, y: 60, width: 1_000, height: 740)
    let origin = ScreenRecordingGuidePositioner.origin(
        windowSize: size,
        settingsFrame: testSettingsFrame.offsetBy(dx: 0, dy: -100),
        visibleFrame: visibleFrame
    )

    #expect(origin.x == 310)
    #expect(origin.y == 72)
    #expect(visibleFrame.contains(CGRect(origin: origin, size: size)))
}

@MainActor
private func makeGuide(
    isGranted: @escaping () -> Bool = { false },
    appURL: URL? = URL(fileURLWithPath: "/Applications/Lupka.app"),
    settingsFrameProvider: @escaping () -> CGRect? = { testSettingsFrame },
    settingsOpener: @escaping (URL) -> Bool = { _ in true }
) -> ScreenRecordingGuideController {
    ScreenRecordingGuideController(
        model: ScreenRecordingGuideModel(
            permission: ScreenCapturePermission(preflight: isGranted)
        ),
        appURL: appURL,
        onError: { Issue.record("Unexpected guide error: \($0)") },
        settingsOpener: settingsOpener,
        settingsFrameProvider: settingsFrameProvider
    )
}
