import LupkaCore

struct UnavailableTranslationService: Translating {
    func translate(_ request: TranslationRequest) async throws -> Translation {
        throw OCRLookupError.translationUnavailable
    }
}
