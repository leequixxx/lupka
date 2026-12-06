import AppKit
import CoreGraphics
import LupkaCore
import SwiftUI
import Testing

@testable import Lupka

@Test @MainActor
func popupControllerPresentsWithoutChangingTheKeyWindow() throws {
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
        in: try makePopupControllerCapture(),
        at: CGPoint(x: 100, y: 100)
    )

    #expect(controller.isVisible)
    #expect(application.keyWindow === previousKeyWindow)
}

@Test @MainActor
func translationDoesNotReopenADismissedPopup() throws {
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
        in: try makePopupControllerCapture(),
        at: CGPoint(x: 100, y: 100)
    )
    controller.dismiss()

    controller.showTranslation(
        Translation(lemma: "target", translation: "цель", partOfSpeech: "noun", note: "")
    )

    #expect(controller.isVisible == false)
}

@Test @MainActor
func screenRecordingPopupAcceptsTheFirstClick() throws {
    let permission = ScreenCapturePermission(preflight: { true })
    permission.recordCaptureDenied()
    var openedURLs: [URL] = []
    let guide = ScreenRecordingGuideController(
        model: ScreenRecordingGuideModel(permission: permission),
        appURL: nil,
        onError: { Issue.record("Unexpected setup error: \($0)") },
        settingsOpener: {
            openedURLs.append($0)
            return true
        },
        settingsFrameProvider: { nil }
    )
    defer { guide.close() }
    let controller = PopupController(onScreenRecordingSetup: guide.show)
    defer { controller.dismiss() }
    controller.showError(ScreenCaptureError.permissionDenied)
    let model = try #require(controller.model)
    let panel = try #require(NSApplication.shared.windows.first { window in
        (window.contentView as? NSHostingView<PopupView>)?.rootView.model === model
    } as? PopupPanel)
    let content = try #require(panel.contentView)
    content.layoutSubtreeIfNeeded()

    #expect(!panel.isKeyWindow)
    #expect(!panel.becomesKeyOnlyIfNeeded)
    let location = CGPoint(x: 60, y: 25)
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = try #require(NSEvent.mouseEvent(
            with: type,
            location: location,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: panel.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: type == .leftMouseDown ? 1 : 0
        ))
        #expect(content.acceptsFirstMouse(for: event))
        panel.sendEvent(event)
    }

    #expect(openedURLs == [ScreenRecordingGuideModel.privacySettingsURL])
    #expect(!controller.isVisible)
}

private func makePopupControllerCapture() throws -> LookupCapture {
    LookupCapture(
        displays: [
            CapturedDisplayFrame(
                image: try makeImage(width: 400, height: 300),
                displayID: 7,
                displayFrame: CGRect(x: 0, y: 0, width: 400, height: 300)
            ),
        ],
        pointer: CGPoint(x: 100, y: 100),
        pointerDisplayID: 7
    )
}
