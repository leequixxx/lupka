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
func welcomeShowsIconsAndCompletedScreenRecordingState() {
    let controller = WelcomeViewController(
        onScreenRecordingSetup: {},
        isScreenRecordingGranted: true
    )
    _ = controller.view

    #expect(controller.stepViews.count == 4)
    #expect(controller.stepViews.allSatisfy { $0.iconView.image != nil })
    #expect(controller.stepViews.first?.isEnabled == false)
    #expect(controller.stepViews.first?.iconView.contentTintColor == .systemGreen)
    #expect(controller.stepViews.first?.accessibilityLabel()?.contains("enabled") == true)
}

@Test @MainActor
func welcomeStepClickKeepsTextUnchanged() throws {
    var actionCount = 0
    let view = WelcomeStepView(
        number: 1,
        title: "Set Up Screen Recording",
        subtitle: "Allow capture.",
        systemImageName: "display",
        isEnabled: true,
        isCompleted: false,
        action: { actionCount += 1 }
    )
    view.frame.size = NSSize(width: 484, height: 76)
    let text = view.textLabel.attributedStringValue.copy() as! NSAttributedString
    let event = try #require(NSEvent.mouseEvent(
        with: .leftMouseDown,
        location: .zero,
        modifierFlags: [],
        timestamp: 0,
        windowNumber: 0,
        context: nil,
        eventNumber: 0,
        clickCount: 1,
        pressure: 1
    ))

    view.mouseDown(with: event)
    #expect(view.textLabel.attributedStringValue.isEqual(to: text))
    view.mouseUp(with: event)
    #expect(actionCount == 1)
    #expect(view.textLabel.attributedStringValue.isEqual(to: text))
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
