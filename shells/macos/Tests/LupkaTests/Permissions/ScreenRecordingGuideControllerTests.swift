import AppKit
import Testing

@testable import Lupka

private let testSettingsFrame = CGRect(x: 100, y: 200, width: 800, height: 600)

@Test @MainActor
func guideShowsOnlyWhileSystemSettingsIsActiveAndVisible() {
    var settingsFrame: CGRect?
    var settingsCount = 0
    let controller = makeGuide(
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
    controller.applicationDidBecomeActive()
    #expect(controller.isVisible)

    settingsFrame = nil
    controller.applicationDidBecomeActive()
    #expect(controller.isVisible == false)
}

@Test @MainActor
func grantClosesAttachedGuideAndRecoveryResumesOriginalLookup() {
    var isGranted = false
    var recoveryCount = 0
    var resumeCount = 0
    var recoveryResume: (() -> Void)?
    let controller = makeGuide(
        isGranted: { isGranted },
        onResumeLookup: { resumeCount += 1 },
        recoveryPresenter: { _, onResume, _ in
            recoveryCount += 1
            recoveryResume = onResume
        }
    )
    controller.show()
    #expect(controller.isVisible)

    isGranted = true
    controller.applicationDidBecomeActive()

    #expect(recoveryCount == 1)
    #expect(controller.isVisible == false)
    recoveryResume?()
    #expect(resumeCount == 1)
}

@Test @MainActor
func dragAndDropNeverRestoresPanelOverAuthentication() {
    var isGranted = false
    var recoveryCount = 0
    let controller = makeGuide(
        isGranted: { isGranted },
        recoveryPresenter: { _, _, _ in recoveryCount += 1 }
    )
    defer { controller.close() }
    controller.show()

    controller.hideForDrag()
    controller.applicationDidBecomeActive()
    #expect(controller.isVisible == false)

    controller.dragDidEnd(completed: false)
    #expect(controller.isVisible)

    controller.hideForDrag()
    controller.dragDidEnd(completed: true)
    controller.applicationDidBecomeActive()
    #expect(controller.isVisible == false)

    isGranted = true
    controller.applicationDidBecomeActive()
    #expect(recoveryCount == 1)
    #expect(controller.isVisible == false)
}

@Test @MainActor
func recoveryOffersTestableRelaunch() {
    var recoveryRelaunch: (() -> Void)?
    var scheduledURLs: [URL] = []
    var terminateCount = 0
    let appURL = URL(fileURLWithPath: "/Applications/Lupka.app")
    let controller = makeGuide(
        isGranted: { true },
        appURL: appURL,
        recoveryPresenter: { _, _, onRelaunch in recoveryRelaunch = onRelaunch },
        relaunchScheduler: { scheduledURLs.append($0) },
        terminate: { terminateCount += 1 }
    )

    controller.show()
    recoveryRelaunch?()

    #expect(scheduledURLs == [appURL])
    #expect(terminateCount == 1)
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
    onResumeLookup: @escaping () -> Void = {},
    settingsFrameProvider: @escaping () -> CGRect? = { testSettingsFrame },
    settingsOpener: @escaping (URL) -> Bool = { _ in true },
    recoveryPresenter: @escaping ScreenRecordingGuideController.RecoveryPresenter = { _, _, _ in },
    relaunchScheduler: @escaping (URL) throws -> Void = { _ in },
    terminate: @escaping () -> Void = {}
) -> ScreenRecordingGuideController {
    ScreenRecordingGuideController(
        model: ScreenRecordingGuideModel(
            permission: ScreenCapturePermission(preflight: isGranted)
        ),
        appURL: appURL,
        onResumeLookup: onResumeLookup,
        onError: { Issue.record("Unexpected guide error: \($0)") },
        settingsOpener: settingsOpener,
        settingsFrameProvider: settingsFrameProvider,
        recoveryPresenter: recoveryPresenter,
        relaunchScheduler: relaunchScheduler,
        terminate: terminate
    )
}
