import Darwin
import Foundation
import LupkaCore

enum L10n {
    static let bundle: Bundle = Bundle.main.bundleIdentifier == "io.lupka.app" ? .main : .module
    static let languagePreference = "interfaceLanguage"
    static let languages = [
        ("en", "English"), ("ru", "Русский"), ("uk", "Українська"),
        ("be", "Беларуская"), ("pl", "Polski"), ("es", "Español"),
    ]

    static var preferredLanguage: String? { UserDefaults.standard.string(forKey: languagePreference) }

    static func resourceBundle(
        for language: String?,
        systemPreferences: [String] = Locale.preferredLanguages
    ) -> Bundle {
        let supported = languages.map { $0.0 }
        let selected: String
        if let language, supported.contains(language) {
            selected = language
        } else if bundle == .main {
            return bundle
        } else {
            // A SwiftPM executable has no localized main bundle to negotiate on behalf of its resources.
            selected = Bundle.preferredLocalizations(from: supported, forPreferences: systemPreferences).first ?? "en"
        }
        guard let url = bundle.url(forResource: selected, withExtension: "lproj"),
              let localizedBundle = Bundle(url: url) else {
            return bundle
        }
        return localizedBundle
    }

    static func text(_ key: String) -> String {
        localized(key, in: resourceBundle(for: preferredLanguage))
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), arguments: arguments)
    }

    static func message(for error: Error, language: String? = preferredLanguage) -> String {
        let resources = resourceBundle(for: language)
        switch error {
        case TranslationError.InvalidConfiguration(let detail):
            return String(format: localized("Invalid translation configuration: %@", in: resources), localized(detail, in: resources))
        case TranslationError.RequestFailed(let detail):
            return String(format: localized("The translation request failed: %@", in: resources), localized(detail, in: resources))
        case TranslationError.HttpStatus(let status):
            return String(format: localized("The translation provider returned HTTP %@.", in: resources), String(status))
        case TranslationError.InvalidResponse(let detail):
            return String(format: localized("Invalid response from the translation provider: %@", in: resources), localized(detail, in: resources))
        case SinkError.InvalidEntry(let detail):
            return backlogError(localized(detail, in: resources), in: resources)
        case SinkError.InvalidData:
            return backlogError(localized("the backlog file contains invalid data", in: resources), in: resources)
        case SinkError.Io:
            return backlogError(localized("the backlog file could not be accessed", in: resources), in: resources)
        case SinkError.FileAccess(let path, let osCode, _, let operation):
            let reason = localized(backlogIOReason(for: osCode, operation: operation), in: resources)
            let detail = osCode.map { "\(reason) (\(path), \($0))" } ?? "\(reason) (\(path))"
            return backlogError(detail, in: resources)
        case SinkError.InvalidEncoding(let path):
            let reason = localized("the backlog file is not valid UTF-8", in: resources)
            return backlogError("\(reason) (\(path))", in: resources)
        case let imageError as BacklogImageFileError:
            let reason = localized(imageIOReason(for: imageError.underlying), in: resources)
            let detail = "\(reason) (\(imageError.path), \(imageError.underlying.code))"
            return String(format: localized("Could not save the backlog image: %@", in: resources), detail)
        default:
            return error.localizedDescription
        }
    }

    private static func backlogIOReason(for osCode: Int32?, operation: FileOperation) -> String {
        switch osCode ?? 0 {
        case EACCES, EPERM:
            switch operation {
            case .read:
                "check that you have permission to read the backlog file"
            case .write:
                "check that you have permission to write to the backlog location"
            case .readWrite:
                "check that you have permission to read and write the backlog file"
            }
        case EROFS:
            "check that you have permission to write to the backlog location"
        case ENOSPC, EDQUOT:
            "free up space at the backlog location"
        case ENOENT:
            "the backlog location does not exist"
        case ENOTDIR, EISDIR:
            "check that the backlog path points to a file in a valid folder"
        default:
            "the backlog file could not be accessed"
        }
    }

    private static func imageIOReason(for error: NSError) -> String {
        if error.domain == NSCocoaErrorDomain {
            switch CocoaError.Code(rawValue: error.code) {
            case .fileWriteFileExists:
                return "a file or folder already exists at the image location"
            case .fileWriteNoPermission, .fileWriteVolumeReadOnly:
                return "check that you have permission to write to the image folder"
            case .fileWriteOutOfSpace:
                return "free up space at the image location"
            default:
                break
            }
        }
        let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError ?? error
        if underlying.domain == NSPOSIXErrorDomain {
            switch underlying.code {
            case Int(EACCES), Int(EPERM), Int(EROFS):
                return "check that you have permission to write to the image folder"
            case Int(ENOSPC), Int(EDQUOT):
                return "free up space at the image location"
            case Int(EEXIST), Int(ENOTDIR):
                return "a file or folder already exists at the image location"
            default:
                break
            }
        }
        return "the image location could not be accessed"
    }

    private static func backlogError(_ detail: String, in resources: Bundle) -> String {
        String(format: localized("Could not save to the backlog: %@", in: resources), detail)
    }

    private static func localized(_ key: String, in resources: Bundle) -> String {
        NSLocalizedString(key, bundle: resources, value: key, comment: "")
    }
}
