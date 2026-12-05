import LupkaCore

struct UnavailableTranslationService: Translating {
    func translate(_ request: TranslationRequest, allowingKeychainInteraction: Bool) async throws -> Translation {
        throw OCRLookupError.translationUnavailable
    }
}
