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

    #expect(controller.stepButtons.count == 4)
    #expect(controller.stepButtons.allSatisfy { button in
        button.subviews.contains { ($0 as? NSImageView)?.image != nil }
    })
    #expect(controller.stepButtons.first?.isEnabled == false)
    #expect(controller.stepButtons.first?.contentTintColor == .systemGreen)
    #expect(controller.stepButtons.first?.accessibilityLabel()?.contains("enabled") == true)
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
