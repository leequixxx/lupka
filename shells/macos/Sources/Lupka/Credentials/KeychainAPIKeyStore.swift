import Foundation
import LocalAuthentication
import Security

protocol APIKeyReading: Sendable {
    func readAPIKey(allowingInteraction: Bool) throws -> String
}

extension APIKeyReading {
    func readAPIKey() throws -> String {
        try readAPIKey(allowingInteraction: false)
    }
}

enum KeychainAPIKeyError: LocalizedError, Equatable {
    case emptyKey
    case invalidData
    case notFound
    case authorizationRequired
    case unexpectedStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .emptyKey:
            L10n.text("The API key must not be empty.")
        case .invalidData:
            L10n.text("The API key stored in Keychain is not valid UTF-8 text.")
        case .notFound:
            L10n.text("No API key is stored in Keychain for the OpenAI-compatible provider.")
        case .authorizationRequired:
            L10n.text("Lupka needs your permission to read the provider key from Keychain.")
        case let .unexpectedStatus(status):
            L10n.format("Keychain could not access the API key (status %@).", String(status))
        }
    }
}

struct KeychainAPIKeyStore: APIKeyReading {
    typealias CopyMatching = @Sendable (
        CFDictionary,
        UnsafeMutablePointer<CFTypeRef?>?
    ) -> OSStatus

    let service: String
    let account: String
    private let copyMatching: CopyMatching

    init(
        service: String = "io.lupka.openai",
        account: String = "default",
        copyMatching: @escaping CopyMatching = SecItemCopyMatching
    ) {
        self.service = service
        self.account = account
        self.copyMatching = copyMatching
    }

    func readAPIKey(allowingInteraction: Bool) throws -> String {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        let authenticationContext = LAContext()
        authenticationContext.interactionNotAllowed = !allowingInteraction
        query[kSecUseAuthenticationContext as String] = authenticationContext
        var item: CFTypeRef?
        let status = copyMatching(query as CFDictionary, &item)
        guard status != errSecItemNotFound else {
            throw KeychainAPIKeyError.notFound
        }
        guard status != errSecInteractionNotAllowed, status != errSecUserCanceled else {
            throw KeychainAPIKeyError.authorizationRequired
        }
        guard status == errSecSuccess else {
            throw KeychainAPIKeyError.unexpectedStatus(status)
        }
        guard let data = item as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty else {
            throw KeychainAPIKeyError.invalidData
        }
        return key
    }

    func saveAPIKey(_ key: String) throws {
        guard !key.isEmpty else {
            throw KeychainAPIKeyError.emptyKey
        }
        let data = Data(key.utf8)
        let status = SecItemCopyMatching(baseQuery as CFDictionary, nil)
        switch status {
        case errSecSuccess:
            let attributes = [kSecValueData as String: data]
            let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
            guard updateStatus == errSecSuccess else {
                throw KeychainAPIKeyError.unexpectedStatus(updateStatus)
            }
        case errSecItemNotFound:
            var item = baseQuery
            item[kSecValueData as String] = data
            let addStatus = SecItemAdd(item as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainAPIKeyError.unexpectedStatus(addStatus)
            }
        default:
            throw KeychainAPIKeyError.unexpectedStatus(status)
        }
    }

    func deleteAPIKey() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainAPIKeyError.unexpectedStatus(status)
        }
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
