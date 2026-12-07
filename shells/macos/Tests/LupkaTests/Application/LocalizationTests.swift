import AppKit
import Foundation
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
    let polish = L10n.resourceBundle(for: "pl")
    #expect(polish.localizedString(forKey: "Welcome to Lupka", value: nil, table: nil) == "Witaj w Lupce")
    #expect(L10n.resourceBundle(for: nil) == L10n.bundle)
    #expect(L10n.resourceBundle(for: "ja") == L10n.bundle)
    #expect(L10n.bundle.developmentLocalization == "en")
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

private func catalog(for code: String) throws -> [String: String] {
    let bundle = L10n.resourceBundle(for: code)
    let url = try #require(bundle.url(forResource: "Localizable", withExtension: "strings"))
    let data = try Data(contentsOf: url)
    let strings = try PropertyListSerialization.propertyList(from: data, format: nil)
    return try #require(strings as? [String: String])
}
