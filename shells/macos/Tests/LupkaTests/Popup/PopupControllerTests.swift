import AppKit
import CoreGraphics
import LupkaCore
import Testing

@testable import Lupka

@Test @MainActor
func popupControllerPresentsWithoutChangingTheKeyWindow() {
    let application = NSApplication.shared
    let previousKeyWindow = application.keyWindow
    let controller = PopupController()
    defer { controller.dismiss() }

    controller.showLoading(
        for: WordSelection(
            target: RecognizedWord(
                text: "target",
                boundingBox: CGRect(x: 20, y: 20, width: 30, height: 10),
                displayID: 7
            ),
            sourceLine: "left target right"
        ),
        at: CGPoint(x: 100, y: 100)
    )

    #expect(controller.isVisible)
    #expect(application.keyWindow === previousKeyWindow)
}

@Test @MainActor
func translationDoesNotReopenADismissedPopup() {
    let controller = PopupController()
    defer { controller.dismiss() }
    controller.showLoading(
        for: WordSelection(
            target: RecognizedWord(
                text: "target",
                boundingBox: CGRect(x: 20, y: 20, width: 30, height: 10),
                displayID: 7
            ),
            sourceLine: "left target right"
        ),
        at: CGPoint(x: 100, y: 100)
    )
    controller.dismiss()

    controller.showTranslation(
        Translation(lemma: "target", translation: "цель", partOfSpeech: "noun", note: "")
    )

    #expect(controller.isVisible == false)
}
