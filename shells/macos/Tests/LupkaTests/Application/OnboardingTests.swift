import AppKit
import Testing

@testable import Lupka

@MainActor
final class StubWelcome: WelcomePresenting {
    private(set) var showCount = 0

    func show() {
        showCount += 1
    }

    func refreshScreenRecordingAccess() {}
}

@Test @MainActor
func appDelegatePresentsWelcomeOnEachLaunchWhileScreenRecordingIsMissing() {
    let welcome = StubWelcome()
    var isGranted = false
    let coordinator = LookupCoordinator(
        capturer: StubCapturer(result: .failure(ScreenCaptureError.permissionDenied)),
        pointerLocator: StubPointerLocator(displayID: 7),
        lookupFlow: RecordingLookupFlow(),
        onError: { _ in }
    )
    func launch(isWelcomeOnLaunchEnabled: Bool = true) {
        let delegate = AppDelegate(
            coordinator: coordinator,
            onError: { _ in },
            welcome: welcome,
            screenCapturePermission: ScreenCapturePermission(preflight: { isGranted }),
            isWelcomeOnLaunchEnabled: isWelcomeOnLaunchEnabled
        )
        delegate.presentWelcomeIfNeeded()
    }

    launch()
    launch()
    #expect(welcome.showCount == 2)

    launch(isWelcomeOnLaunchEnabled: false)
    #expect(welcome.showCount == 2)

    isGranted = true
    launch()
    #expect(welcome.showCount == 2)
}

@Test @MainActor
func returningFromSettingsUpdatesWelcomeAndClosesTheGuide() throws {
    var isGranted = false
    let permission = ScreenCapturePermission(preflight: { isGranted })
    let guide = ScreenRecordingGuideController(
        model: ScreenRecordingGuideModel(permission: permission),
        appURL: nil,
        onError: { Issue.record("Unexpected setup error: \($0)") },
        settingsOpener: { _ in true },
        settingsFrameProvider: { CGRect(x: 100, y: 200, width: 800, height: 600) }
    )
    guide.show()
    defer { guide.close() }
    #expect(guide.isVisible)
    let controller = WelcomeWindowController(
        onScreenRecordingSetup: {},
        isScreenRecordingGranted: permission.hasAccess,
        onScreenRecordingGranted: guide.close
    )
    let delegate = AppDelegate(
        coordinator: LookupCoordinator(
            capturer: StubCapturer(result: .failure(ScreenCaptureError.permissionDenied)),
            pointerLocator: StubPointerLocator(displayID: 7),
            lookupFlow: RecordingLookupFlow(),
            onError: { _ in }
        ),
        onError: { _ in },
        welcome: controller,
        screenCapturePermission: permission
    )
    controller.show()
    defer { controller.close() }
    let window = try #require(controller.window)
    let welcome = try #require(window.contentViewController as? WelcomeViewController)
    let step = try #require(welcome.stepViews.first)
    #expect(step.isEnabled)

    isGranted = true
    delegate.applicationDidBecomeActive(Notification(name: NSApplication.didBecomeActiveNotification))

    #expect(controller.window === window)
    #expect(!step.isEnabled)
    #expect(step.iconView.contentTintColor == .systemGreen)
    #expect(!guide.isVisible)
}

@Test @MainActor
func welcomeListsPlannedSetupStepsWithoutEnablingThem() {
    #expect(WelcomeViewController.steps.map(\.title) == [
        "Set Up Screen Recording",
        "Set Up Models",
        "Set Up Translators",
        "Set Up Applications",
    ])
    #expect(WelcomeViewController.steps.first?.isEnabled == true)
    #expect(WelcomeViewController.steps.dropFirst().allSatisfy { !$0.isEnabled })
    #expect(WelcomeViewController.steps[2].subtitle.contains("source and target languages"))
    #expect(WelcomeViewController.steps[3].subtitle.contains("bundle ID"))
}

@Test @MainActor
func welcomeShowsIconsAndCompletedScreenRecordingState() throws {
    let controller = WelcomeViewController(
        onScreenRecordingSetup: {},
        isScreenRecordingGranted: true
    )
    let stack = try #require(controller.view.subviews.first as? NSStackView)
    let header = try #require(stack.arrangedSubviews.first as? NSStackView)
    let appIcon = try #require(header.arrangedSubviews.first as? NSImageView)

    #expect(appIcon.image != nil)
    #expect(controller.stepViews.count == 4)
    #expect(controller.stepViews.allSatisfy { $0.iconView.image != nil })
    #expect(controller.stepViews.first?.isEnabled == false)
    #expect(controller.stepViews.first?.iconView.contentTintColor == .systemGreen)
    #expect(controller.stepViews.first?.accessibilityLabel()?.contains("enabled") == true)
}

@Test @MainActor
func welcomeStepClickKeepsTextUnchanged() throws {
    var actionCount = 0
    let controller = WelcomeViewController(onScreenRecordingSetup: { actionCount += 1 })
    let window = NSWindow(contentViewController: controller)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    window.setContentSize(controller.view.fittingSize)
    window.orderFront(nil)
    window.becomeKey()
    controller.view.layoutSubtreeIfNeeded()

    let step = try #require(controller.stepViews.first)
    let label = step.textLabel
    let frame = label.frame
    let text = NSAttributedString(attributedString: label.attributedStringValue)
    let location = label.convert(NSPoint(x: label.bounds.midX, y: label.bounds.midY), to: nil)

    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = try #require(NSEvent.mouseEvent(
            with: type,
            location: location,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: type == .leftMouseDown ? 1 : 0
        ))
        window.sendEvent(event)
        controller.view.layoutSubtreeIfNeeded()
        #expect(label.frame == frame)
        #expect(label.attributedStringValue.isEqual(to: text))
    }
    #expect(actionCount == 1)
}

@Test @MainActor
func welcomeStepSupportsAccessibilityPress() throws {
    var actionCount = 0
    let controller = WelcomeViewController(onScreenRecordingSetup: { actionCount += 1 })
    _ = controller.view
    let step = try #require(controller.stepViews.first)

    #expect(step.accessibilityPerformPress())
    #expect(actionCount == 1)

    controller.updateScreenRecordingAccess(isGranted: true)

    #expect(!step.accessibilityPerformPress())
    #expect(actionCount == 1)
}

@Test @MainActor
func welcomeScreenRecordingStepOpensSetup() {
    var setupCount = 0
    let controller = WelcomeWindowController(onScreenRecordingSetup: { setupCount += 1 })
    controller.show()

    controller.selectScreenRecording()

    #expect(setupCount == 1)
    #expect(controller.isVisible == false)
}

@Test @MainActor
func grantedWelcomeDoesNotReopenScreenRecordingSetup() {
    var setupCount = 0
    let controller = WelcomeWindowController(
        onScreenRecordingSetup: { setupCount += 1 },
        isScreenRecordingGranted: { true }
    )
    controller.show()
    defer { controller.close() }

    controller.selectScreenRecording()

    #expect(setupCount == 0)
    #expect(controller.isVisible)
}

@Test(arguments: [false, true]) @MainActor
func openWelcomeEnablesTheSetupButtonAfterDenial(preflightStillGranted: Bool) throws {
    var isGranted = true
    let permission = ScreenCapturePermission(preflight: { isGranted })
    var setupCount = 0
    let controller = WelcomeWindowController(
        onScreenRecordingSetup: { setupCount += 1 },
        isScreenRecordingGranted: permission.hasAccess
    )
    controller.show()
    defer { controller.close() }
    let window = try #require(controller.window)
    let welcome = try #require(window.contentViewController as? WelcomeViewController)
    let step = try #require(welcome.stepViews.first)
    #expect(!step.isEnabled)

    if preflightStillGranted {
        permission.recordCaptureDenied()
    } else {
        isGranted = false
    }
    controller.refreshScreenRecordingAccess()

    #expect(controller.window === window)
    #expect(step.isEnabled)
    #expect(step.textLabel.stringValue.contains(WelcomeViewController.steps[0].subtitle))
    #expect(step.iconView.contentTintColor == .labelColor)

    welcome.view.layoutSubtreeIfNeeded()
    let location = step.convert(NSPoint(x: step.bounds.midX, y: step.bounds.midY), to: nil)
    window.becomeKey()
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = try #require(NSEvent.mouseEvent(
            with: type,
            location: location,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: type == .leftMouseDown ? 1 : 0
        ))
        window.sendEvent(event)
    }
    #expect(setupCount == 1)
    #expect(controller.window == nil)
    controller.show()
    #expect(controller.window !== window)
}
