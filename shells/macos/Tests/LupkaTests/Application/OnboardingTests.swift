import Foundation
import Testing

@testable import Lupka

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
func welcomeScreenRecordingStepOpensSetup() {
    var setupCount = 0
    let controller = WelcomeWindowController(onScreenRecordingSetup: { setupCount += 1 })
    controller.show()

    controller.selectScreenRecording()

    #expect(setupCount == 1)
    #expect(controller.isVisible == false)
}
