import Foundation
import LocalAuthentication
import Security
import Testing

@testable import Lupka

private final class KeychainQueryRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private let status: OSStatus
    private var recordedInteractionPolicy: [Bool] = []

    var interactionPolicy: [Bool] {
        lock.withLock { recordedInteractionPolicy }
    }

    init(status: OSStatus) {
        self.status = status
    }

    func copyMatching(
        query: CFDictionary,
        result: UnsafeMutablePointer<CFTypeRef?>?
    ) -> OSStatus {
        let values = query as NSDictionary
        let context = values[kSecUseAuthenticationContext as String] as? LAContext
        lock.withLock {
            if let context {
                recordedInteractionPolicy.append(context.interactionNotAllowed)
            }
        }
        return status
    }
}

@Test
func defaultKeychainLookupDisallowsInteractionAndMapsDeniedConsent() {
    let recorder = KeychainQueryRecorder(status: errSecInteractionNotAllowed)
    let store = KeychainAPIKeyStore(copyMatching: recorder.copyMatching)

    #expect(throws: KeychainAPIKeyError.authorizationRequired) {
        try store.readAPIKey()
    }
    #expect(recorder.interactionPolicy == [true])
}

@Test
func explicitKeychainAuthorizationAllowsInteractionAndMapsCancellation() {
    let recorder = KeychainQueryRecorder(status: errSecUserCanceled)
    let store = KeychainAPIKeyStore(copyMatching: recorder.copyMatching)

    #expect(throws: KeychainAPIKeyError.authorizationRequired) {
        try store.readAPIKey(allowingInteraction: true)
    }
    #expect(recorder.interactionPolicy == [false])
}

@Test
func keychainAPIKeyRoundTrip() throws {
    let store = KeychainAPIKeyStore(
        service: "io.lupka.tests.\(UUID().uuidString)",
        account: "provider"
    )
    defer { try? store.deleteAPIKey() }

    try store.saveAPIKey("first-test-key")
    #expect(try store.readAPIKey() == "first-test-key")

    try store.saveAPIKey("updated-test-key")
    #expect(try store.readAPIKey() == "updated-test-key")

    try store.deleteAPIKey()
    #expect(throws: KeychainAPIKeyError.notFound) {
        try store.readAPIKey()
    }
}

@Test
func keychainRejectsAnEmptyKey() {
    let store = KeychainAPIKeyStore(
        service: "io.lupka.tests.\(UUID().uuidString)",
        account: "provider"
    )

    #expect(throws: KeychainAPIKeyError.emptyKey) {
        try store.saveAPIKey("")
    }
}
