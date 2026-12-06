import AppKit
import Foundation
import Testing

@testable import Lupka

@MainActor
final class StubWelcome: WelcomePresenting {
    private(set) var showCount = 0

    func show() {
        showCount += 1
    }
}

final class StubOnboardingStore: OnboardingStoring {
    private(set) var hasPresentedWelcome = false
    private(set) var presentationCount = 0

    func markWelcomePresented() {
        hasPresentedWelcome = true
        presentationCount += 1
    }
}

@Test
func welcomeIsPresentedOnlyOnce() {
    let suiteName = "io.lupka.tests.onboarding.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let store = UserDefaultsOnboardingStore(defaults: defaults)

    #expect(store.hasPresentedWelcome == false)
    store.markWelcomePresented()
    #expect(store.hasPresentedWelcome)
}

@Test @MainActor
func appDelegatePresentsWelcomeOnlyOnFirstLaunch() {
    let welcome = StubWelcome()
    let store = StubOnboardingStore()
    let coordinator = LookupCoordinator(
        capturer: StubCapturer(result: .failure(ScreenCaptureError.permissionDenied)),
        pointerLocator: StubPointerLocator(displayID: 7),
        lookupFlow: RecordingLookupFlow(),
        onError: { _ in }
    )
    let delegate = AppDelegate(
        coordinator: coordinator,
        onError: { _ in },
        welcome: welcome,
        onboardingStore: store
    )

    delegate.presentWelcomeIfNeeded()
    delegate.presentWelcomeIfNeeded()

    #expect(welcome.showCount == 1)
    #expect(store.presentationCount == 1)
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
