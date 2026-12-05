import Foundation

protocol OnboardingStoring {
    var hasPresentedWelcome: Bool { get }
    func markWelcomePresented()
}

struct UserDefaultsOnboardingStore: OnboardingStoring {
    static let presentationKey = "io.lupka.onboarding.presentedWelcome"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var hasPresentedWelcome: Bool {
        defaults.bool(forKey: Self.presentationKey)
    }

    func markWelcomePresented() {
        defaults.set(true, forKey: Self.presentationKey)
    }
}
