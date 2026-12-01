import Foundation
import Testing

@testable import Lupka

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
