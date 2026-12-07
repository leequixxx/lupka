import Foundation
import LupkaCore

enum L10n {
    static let bundle: Bundle = Bundle.main.bundleIdentifier == "io.lupka.app" ? .main : .module
    static let languagePreference = "interfaceLanguage"
    static let languages = [
        ("en", "English"), ("ru", "Русский"), ("uk", "Українська"),
        ("be", "Беларуская"), ("pl", "Polski"), ("es", "Español"),
    ]

    static func resourceBundle(for language: String?) -> Bundle {
        guard let language, languages.contains(where: { $0.0 == language }),
              let url = bundle.url(forResource: language, withExtension: "lproj"),
              let localizedBundle = Bundle(url: url) else {
            return bundle
        }
        return localizedBundle
    }

    static func text(_ key: String) -> String {
        let language = UserDefaults.standard.string(forKey: languagePreference)
        return NSLocalizedString(key, bundle: resourceBundle(for: language), value: key, comment: "")
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), arguments: arguments)
    }

    static func message(for error: Error) -> String {
        switch error {
        case TranslationError.InvalidConfiguration(let detail):
            format("Invalid translation configuration: %@", detail)
        case TranslationError.RequestFailed(let detail):
            format("The translation request failed: %@", detail)
        case TranslationError.HttpStatus(let status):
            format("The translation provider returned HTTP %@.", String(status))
        case TranslationError.InvalidResponse(let detail):
            format("Invalid response from the translation provider: %@", detail)
        case SinkError.InvalidEntry(let detail), SinkError.InvalidData(let detail), SinkError.Io(let detail):
            format("Could not save to the backlog: %@", detail)
        default:
            error.localizedDescription
        }
    }
}
