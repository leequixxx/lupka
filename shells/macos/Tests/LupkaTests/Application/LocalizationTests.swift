import AppKit
import Darwin
import Foundation
import LupkaCore
import Testing
@testable import Lupka

@Test
func eachInterfaceLanguageHasACompleteCatalog() throws {
    let english = try catalog(for: "en")
    #expect(english["Welcome to Lupka"] == "Welcome to Lupka")
    for (code, _) in L10n.languages {
        let translations = try catalog(for: code)
        #expect(Set(translations.keys) == Set(english.keys))
        #expect(translations.values.allSatisfy { !$0.isEmpty })
        if code != "en" {
            #expect(translations["Welcome to Lupka"] != english["Welcome to Lupka"])
        }
    }
}

@Test
func interfaceLanguageOverrideUsesTheRequestedBundle() {
    let polish = L10n.resourceBundle(for: "pl", systemPreferences: ["ru"])
    #expect(polish.localizedString(forKey: "Welcome to Lupka", value: nil, table: nil) == "Witaj w Lupce")
    #expect(L10n.bundle.developmentLocalization == "en")
}

@Test
func swiftPMUsesSupportedSystemPreferencesAndFallsBackToEnglish() {
    let key = "Welcome to Lupka"
    let spanish = L10n.resourceBundle(for: nil, systemPreferences: ["es-MX"])
    let polish = L10n.resourceBundle(for: "ja", systemPreferences: ["ja", "pl"])
    let english = L10n.resourceBundle(for: nil, systemPreferences: ["ja"])

    #expect(spanish.localizedString(forKey: key, value: nil, table: nil) == "Te damos la bienvenida a Lupka")
    #expect(polish.localizedString(forKey: key, value: nil, table: nil) == "Witaj w Lupce")
    #expect(english.localizedString(forKey: key, value: nil, table: nil) == key)
}

@Test
func providerErrorsLocalizeBothTheCategoryAndTheCause() {
    let timeout = TranslationError.RequestFailed("the request timed out")
    let invalidResponse = TranslationError.InvalidResponse("the first choice has no message content")
    let configuration = TranslationError.InvalidConfiguration("model must not be empty")

    #expect(L10n.message(for: timeout, language: "pl") == "Żądanie tłumaczenia nie powiodło się: upłynął limit czasu")
    #expect(L10n.message(for: invalidResponse, language: "es") == "Respuesta no válida del proveedor de traducción: la primera opción de la respuesta no contiene texto")
    #expect(L10n.message(for: configuration, language: "ru") == "Неверные настройки перевода: укажите модель")
}

@Test
func backlogFileErrorsUseTheChosenLanguageAndKeepThePath() {
    let path = "/tmp/words:notes.md"
    let denied = SinkError.FileAccess(path: path, osCode: EACCES, detail: "Permission denied", operation: .write)
    let readDenied = SinkError.FileAccess(path: path, osCode: EACCES, detail: "Permission denied", operation: .read)
    let full = SinkError.FileAccess(path: path, osCode: ENOSPC, detail: "No space left on device", operation: .write)
    let unknown = SinkError.FileAccess(path: path, osCode: nil, detail: "write failed", operation: .write)

    #expect(L10n.message(for: denied, language: "pl") ==
        "Nie można zapisać na liście słów: sprawdź, czy masz uprawnienia do zapisu w miejscu przechowywania listy słów (\(path), \(EACCES))")
    #expect(L10n.message(for: readDenied, language: "pl") ==
        "Nie można zapisać na liście słów: sprawdź, czy masz uprawnienia do odczytu pliku listy słów (\(path), \(EACCES))")
    #expect(L10n.message(for: full, language: "es").contains("libera espacio"))
    #expect(L10n.message(for: unknown, language: "ru").contains("не удалось получить доступ"))
}

@Test
func markdownBacklogPassesTheFileErrorCodeAcrossTheCoreBoundary() {
    let path = "/dev/null/words.md"
    do {
        _ = try markdownSinkContains(path: path, lemma: "word")
        Issue.record("Expected an error for a backlog inside a non-directory.")
    } catch SinkError.FileAccess(let failedPath, let code, _, let operation) {
        #expect(failedPath == path)
        #expect(code == ENOTDIR)
        #expect(operation == .read)
    } catch {
        Issue.record("Unexpected backlog error: \(error)")
    }
}

@Test @MainActor
func welcomeLanguagePickerFitsInTheLowerRight() throws {
    let controller = WelcomeViewController(onScreenRecordingSetup: {})
    let view = controller.view
    view.frame.size = view.fittingSize
    view.layoutSubtreeIfNeeded()

    let footer = try #require(view.subviews.last as? NSStackView)
    let picker = try #require(footer.arrangedSubviews.last as? NSPopUpButton)
    let step = try #require(controller.stepViews.last)
    let pickerFrame = picker.convert(picker.bounds, to: view)
    let stepFrame = step.convert(step.bounds, to: view)

    #expect(picker.itemArray.dropFirst().compactMap { $0.representedObject as? String } == L10n.languages.map { $0.0 })
    #expect(pickerFrame.width >= picker.intrinsicContentSize.width)
    #expect(pickerFrame.maxY < stepFrame.minY)
    #expect(abs(pickerFrame.maxX - stepFrame.maxX) < 2)
}

@Test @MainActor
func welcomeWindowMovesUpOnlyWhenTheNewHeightWouldHideTheFooter() {
    let visibleFrame = NSRect(x: -1_000, y: -300, width: 1_000, height: 900)
    let topLeft = NSPoint(x: -650, y: 310)

    #expect(WelcomeWindowController.topLeftAfterLanguageChange(
        topLeft, windowHeight: 610, visibleFrame: visibleFrame
    ) == topLeft)
    #expect(WelcomeWindowController.topLeftAfterLanguageChange(
        topLeft, windowHeight: 659, visibleFrame: visibleFrame
    ) == NSPoint(x: -650, y: 359))
    #expect(WelcomeWindowController.topLeftAfterLanguageChange(
        topLeft, windowHeight: 659, visibleFrame: nil
    ) == topLeft)
}

@Test(arguments: L10n.languages.map { $0.0 })
@MainActor
func welcomeApplicationsCardFitsLocalizedText(language: String) throws {
    let strings = try catalog(for: language)
    let title = try #require(strings["Set Up Applications"])
    let subtitle = try #require(strings["Not available yet. Match apps by title or bundle ID and configure translators, capture, word selection, and context."])
    let width = WelcomeViewController.contentWidth
    let card = WelcomeStepView(
        number: 4,
        title: title,
        subtitle: subtitle,
        width: width,
        systemImageName: "square.grid.2x2",
        isEnabled: false,
        isCompleted: false,
        action: {}
    )
    card.widthAnchor.constraint(equalToConstant: width).isActive = true
    card.frame.size = card.fittingSize
    card.layoutSubtreeIfNeeded()

    let label = card.textLabel
    let cell = try #require(label.cell)
    let requiredSize = cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: label.bounds.width, height: 1_000))
    #expect(label.bounds.height + 1 >= requiredSize.height)
    #expect(label.frame.minY >= 11)
    #expect(card.bounds.maxY - label.frame.maxY >= 11)
}

private func catalog(for code: String) throws -> [String: String] {
    let bundle = L10n.resourceBundle(for: code)
    let url = try #require(bundle.url(forResource: "Localizable", withExtension: "strings"))
    let data = try Data(contentsOf: url)
    let strings = try PropertyListSerialization.propertyList(from: data, format: nil)
    return try #require(strings as? [String: String])
}
