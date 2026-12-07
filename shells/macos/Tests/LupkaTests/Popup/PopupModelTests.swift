import CoreGraphics
import Foundation
import LupkaCore
import Testing

@testable import Lupka

private enum StubPopupError: LocalizedError {
    case failed

    var errorDescription: String? {
        "Synthetic popup failure"
    }
}

@Test @MainActor
func popupShowsOCRSelectionWhileTranslationIsLoading() {
    let selection = makePopupSelection()
    let model = PopupModel(selection: selection)

    #expect(model.state == .loading)
    #expect(model.selection == selection)
    #expect(model.translation == nil)
}

@Test @MainActor
func popupShowsAllTranslationFieldsWhenTranslationArrives() {
    let translation = makePopupTranslation()
    let model = PopupModel(selection: makePopupSelection())

    model.showTranslation(translation)

    #expect(model.state == .translated)
    #expect(model.translation == translation)
    #expect(model.translation?.lemma == "target")
    #expect(model.translation?.partOfSpeech == "noun")
    #expect(model.translation?.translation == "цель")
    #expect(model.translation?.note == "A result or objective.")
    #expect(model.selection?.sourceLine == "left target right")
}

@Test @MainActor
func refreshingPopupLanguageKeepsTheCurrentTranslation() {
    let selection = makePopupSelection()
    let translation = makePopupTranslation()
    let model = PopupModel(selection: selection)
    model.showTranslation(translation)

    model.refreshLanguage()

    #expect(model.state == .translated)
    #expect(model.selection == selection)
    #expect(model.translation == translation)
}

@Test @MainActor
func authorizationKeepsTheSelectionAndShowsTheTranslationAfterExplicitApproval() async {
    let model = PopupModel(selection: makePopupSelection())
    var authorizationCount = 0
    model.showAuthorizationRequired {
        authorizationCount += 1
        return makePopupTranslation()
    }

    #expect(model.state == .authorizationRequired)
    #expect(model.selection == makePopupSelection())
    #expect(model.translation == nil)
    #expect(authorizationCount == 0)

    await model.authorizeTranslation()
    await model.authorizeTranslation()

    #expect(model.state == .translated)
    #expect(model.translation == makePopupTranslation())
    #expect(authorizationCount == 1)
}

@Test @MainActor
func cancellingKeychainAuthorizationKeepsTheAuthorizeActionAvailable() async {
    let model = PopupModel(selection: makePopupSelection())
    model.showAuthorizationRequired {
        throw KeychainAPIKeyError.authorizationRequired
    }

    await model.authorizeTranslation()

    #expect(model.state == .authorizationRequired)
    #expect(model.selection == makePopupSelection())
}

@Test @MainActor
func keychainAuthorizationStateDoesNotAutomaticallyDismiss() async throws {
    var dismissalCount = 0
    let model = PopupModel(
        selection: makePopupSelection(),
        errorDismissalDelay: 0.005,
        onDismiss: { _ in dismissalCount += 1 }
    )
    model.showAuthorizationRequired {
        makePopupTranslation()
    }

    try await Task.sleep(nanoseconds: 20_000_000)

    #expect(model.state == .authorizationRequired)
    #expect(dismissalCount == 0)
}

@Test @MainActor
func invalidationDuringAuthorizationPreventsLateErrorDismissal() async throws {
    var authorizationStarted = false
    var dismissalCount = 0
    let model = PopupModel(
        selection: makePopupSelection(),
        errorDismissalDelay: 0.005,
        onDismiss: { _ in dismissalCount += 1 }
    )
    model.showAuthorizationRequired {
        authorizationStarted = true
        try await Task.sleep(nanoseconds: 50_000_000)
        throw StubPopupError.failed
    }
    let authorization = Task {
        await model.authorizeTranslation()
    }
    for _ in 0..<100 where !authorizationStarted {
        try await Task.sleep(nanoseconds: 1_000_000)
    }
    #expect(authorizationStarted)

    model.invalidate()
    await authorization.value
    try await Task.sleep(nanoseconds: 20_000_000)

    #expect(dismissalCount == 0)
}

@Test @MainActor
func popupShowsExistingLemmaAsAlreadySavedImmediately() {
    let model = PopupModel(
        selection: makePopupSelection(),
        containsLemma: { $0.caseInsensitiveCompare("Target") == .orderedSame }
    )

    model.showTranslation(makePopupTranslation())

    #expect(model.state == .alreadySaved)
}

@Test @MainActor
func successfulSaveUsesTheSelectionAndTranslation() async {
    let selection = makePopupSelection()
    let translation = makePopupTranslation()
    var savedValues: [(WordSelection, Translation)] = []
    let model = PopupModel(
        selection: selection,
        saveHandler: { savedSelection, savedTranslation in
            savedValues.append((savedSelection, savedTranslation))
            return .saved
        }
    )
    model.showTranslation(translation)

    await model.save()

    #expect(model.state == .saved)
    #expect(model.isSaving == false)
    #expect(savedValues.count == 1)
    #expect(savedValues.first?.0 == selection)
    #expect(savedValues.first?.1 == translation)
}

@Test @MainActor
func duplicateSaveOutcomeShowsAlreadySaved() async {
    let model = PopupModel(
        selection: makePopupSelection(),
        saveHandler: { _, _ in .alreadySaved }
    )
    model.showTranslation(makePopupTranslation())

    await model.save()

    #expect(model.state == .alreadySaved)
}

@Test @MainActor
func saveFailureShowsErrorAndDismissesAfterTheConfiguredDelay() async throws {
    var dismissalCount = 0
    let model = PopupModel(
        selection: makePopupSelection(),
        saveHandler: { _, _ in throw StubPopupError.failed },
        errorDismissalDelay: 0.005,
        onDismiss: { _ in dismissalCount += 1 }
    )
    model.showTranslation(makePopupTranslation())

    await model.save()

    #expect(model.state == .error("Synthetic popup failure"))
    #expect(dismissalCount == 0)

    for _ in 0..<100 where dismissalCount == 0 {
        try await Task.sleep(nanoseconds: 10_000_000)
    }

    #expect(dismissalCount == 1)
}

@Test @MainActor
func unavailableBacklogProducesAnErrorInsteadOfAFalseSavedState() async {
    let model = PopupModel(selection: makePopupSelection())
    model.showTranslation(makePopupTranslation())

    await model.save()

    #expect(model.state == .error(PopupInteractionError.backlogUnavailable.localizedDescription))
}

@Test @MainActor
func saveIsUnavailableUntilTranslationArrives() async {
    let model = PopupModel(
        selection: makePopupSelection(),
        saveHandler: { _, _ in
            Issue.record("Save must not run before translation")
            return .saved
        }
    )

    await model.save()

    #expect(model.state == .loading)
}

@Test @MainActor
func manualDismissalCancelsAutomaticErrorDismissal() async throws {
    var dismissalCount = 0
    let model = PopupModel(
        selection: makePopupSelection(),
        errorDismissalDelay: 0.01,
        onDismiss: { _ in dismissalCount += 1 }
    )
    model.showError(StubPopupError.failed)

    model.dismiss()
    try await Task.sleep(nanoseconds: 50_000_000)

    #expect(dismissalCount == 1)
}

private func makePopupSelection() -> WordSelection {
    WordSelection(
        target: RecognizedWord(
            text: "targets",
            boundingBox: CGRect(x: 20, y: 20, width: 30, height: 10),
            displayID: 7
        ),
        sourceLine: "left target right"
    )
}

private func makePopupTranslation() -> Translation {
    Translation(
        lemma: "target",
        translation: "цель",
        partOfSpeech: "noun",
        note: "A result or objective."
    )
}
