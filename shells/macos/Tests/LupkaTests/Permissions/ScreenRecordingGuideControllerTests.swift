import AppKit
import Testing

@testable import Lupka

@Test @MainActor
func guideOpensSettingsImmediatelyBeforePermissionRequest() {
    var requestCount = 0
    var settingsCount = 0
    let model = ScreenRecordingGuideModel(
        permission: ScreenCapturePermission(
            preflight: { false },
            request: {
                requestCount += 1
                return false
            }
        )
    )
    let controller = ScreenRecordingGuideController(
        model: model,
        appURL: URL(fileURLWithPath: "/Applications/Lupka.app"),
        onResumeLookup: {},
        onError: { Issue.record("Unexpected guide error: \($0)") },
        settingsOpener: { _ in
            settingsCount += 1
            return true
        },
        activate: {},
        terminate: {}
    )
    defer { controller.close() }

    controller.show()

    #expect(controller.isVisible)
    #expect(requestCount == 0)
    #expect(settingsCount == 1)
}

@Test @MainActor
func deniedRequestOpensPrivacySettingsBesideVisibleGuide() {
    var openedURLs: [URL] = []
    let controller = ScreenRecordingGuideController(
        model: ScreenRecordingGuideModel(
            permission: ScreenCapturePermission(preflight: { false }, request: { false })
        ),
        appURL: URL(fileURLWithPath: "/Applications/Lupka.app"),
        onResumeLookup: {},
        onError: { Issue.record("Unexpected guide error: \($0)") },
        settingsOpener: {
            openedURLs.append($0)
            return true
        },
        activate: {},
        terminate: {}
    )
    defer { controller.close() }
    controller.show()

    controller.requestAccess()

    #expect(openedURLs == [ScreenRecordingGuideModel.privacySettingsURL])
    #expect(controller.isVisible)
}

@Test @MainActor
func returningAfterGrantRechecksAndResumesLookup() {
    var isGranted = false
    var resumeCount = 0
    let model = ScreenRecordingGuideModel(
        permission: ScreenCapturePermission(preflight: { isGranted }, request: { false })
    )
    let controller = ScreenRecordingGuideController(
        model: model,
        appURL: URL(fileURLWithPath: "/Applications/Lupka.app"),
        onResumeLookup: { resumeCount += 1 },
        onError: { Issue.record("Unexpected guide error: \($0)") },
        activate: {},
        terminate: {}
    )
    controller.show()

    isGranted = true
    controller.applicationDidBecomeActive()
    #expect(model.state == .granted)

    controller.resumeLookup()

    #expect(resumeCount == 1)
    #expect(controller.isVisible == false)
}

@Test @MainActor
func revokedAccessBlocksResumeAndReturnsToSettings() {
    var isGranted = true
    var resumeCount = 0
    var settingsCount = 0
    let model = ScreenRecordingGuideModel(
        permission: ScreenCapturePermission(preflight: { isGranted }, request: { false })
    )
    let controller = ScreenRecordingGuideController(
        model: model,
        appURL: URL(fileURLWithPath: "/Applications/Lupka.app"),
        onResumeLookup: { resumeCount += 1 },
        onError: { Issue.record("Unexpected guide error: \($0)") },
        settingsOpener: { _ in
            settingsCount += 1
            return true
        },
        activate: {},
        terminate: {}
    )
    defer { controller.close() }
    controller.show()

    isGranted = false
    controller.applicationDidBecomeActive()
    controller.resumeLookup()

    #expect(model.state == .required)
    #expect(resumeCount == 0)
    #expect(settingsCount == 1)
}

@Test @MainActor
func dragHidesGuideUntilCancellationAndCompletedDropStaysHidden() {
    let controller = ScreenRecordingGuideController(
        model: ScreenRecordingGuideModel(
            permission: ScreenCapturePermission(preflight: { false }, request: { false })
        ),
        appURL: URL(fileURLWithPath: "/Applications/Lupka.app"),
        onResumeLookup: {},
        onError: { Issue.record("Unexpected guide error: \($0)") },
        settingsOpener: { _ in true },
        activate: {},
        terminate: {}
    )
    defer { controller.close() }
    controller.show()

    controller.hideForDrag()
    #expect(controller.isVisible == false)

    controller.dragDidEnd(completed: false)
    #expect(controller.isVisible)

    controller.hideForDrag()
    controller.dragDidEnd(completed: true)
    #expect(controller.isVisible == false)
}

@Test @MainActor
func grantedGuideOffersTestableRelaunch() {
    var scheduledURLs: [URL] = []
    var terminateCount = 0
    let appURL = URL(fileURLWithPath: "/Applications/Lupka.app")
    let controller = ScreenRecordingGuideController(
        model: ScreenRecordingGuideModel(
            permission: ScreenCapturePermission(preflight: { true }, request: { true })
        ),
        appURL: appURL,
        onResumeLookup: {},
        onError: { Issue.record("Unexpected guide error: \($0)") },
        relaunchScheduler: { scheduledURLs.append($0) },
        activate: {},
        terminate: { terminateCount += 1 }
    )
    defer { controller.close() }
    controller.show()

    controller.relaunch()

    #expect(scheduledURLs == [appURL])
    #expect(terminateCount == 1)
}

@Test
func guideAttachesToBottomCenterOfSettings() {
    let visibleFrame = CGRect(x: 0, y: 0, width: 1_000, height: 800)
    let settingsFrame = CGRect(x: 100, y: 200, width: 800, height: 600)

    let origin = ScreenRecordingGuidePositioner.origin(
        windowSize: CGSize(width: 380, height: 140),
        settingsFrame: settingsFrame,
        visibleFrame: visibleFrame
    )

    #expect(origin.x == 310)
    #expect(origin.y == 212)
}
