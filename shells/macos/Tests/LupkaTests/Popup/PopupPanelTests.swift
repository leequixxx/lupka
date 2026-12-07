import AppKit
import Testing

@testable import Lupka

@Test @MainActor
func popupPanelIsNonActivatingAndCannotBecomeMain() {
    let panel = makePopupPanel()
    defer { panel.close() }

    #expect(panel.styleMask.contains(.nonactivatingPanel))
    #expect(panel.canBecomeMain == false)
    #expect(panel.hidesOnDeactivate == false)
}

@Test @MainActor
func popupPanelJoinsFullscreenSpacesAboveOtherWindows() {
    let panel = makePopupPanel()
    defer { panel.close() }

    #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
    #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))
    #expect(panel.level == .screenSaver)
}

@Test @MainActor
func escapeClosesPopupPanel() {
    var closeCount = 0
    let panel = makePopupPanel(onClose: { closeCount += 1 })
    defer { panel.close() }
    let event = NSEvent.keyEvent(
        with: .keyDown,
        location: .zero,
        modifierFlags: [],
        timestamp: 0,
        windowNumber: panel.windowNumber,
        context: nil,
        characters: "\u{1b}",
        charactersIgnoringModifiers: "\u{1b}",
        isARepeat: false,
        keyCode: 53
    )

    if let event {
        panel.keyDown(with: event)
    } else {
        Issue.record("Could not create an Escape key event")
    }

    #expect(closeCount == 1)
}

@Test
func popupOriginAppearsBelowAndRightOfPointer() {
    let origin = PopupPositioner.origin(
        near: CGPoint(x: 100, y: 500),
        panelSize: CGSize(width: 360, height: 200),
        visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 900)
    )

    #expect(origin == CGPoint(x: 116, y: 284))
}

@Test
func popupOriginStaysInsideThePointerScreen() {
    let visibleFrame = CGRect(x: -1_280, y: 25, width: 1_280, height: 875)
    let origin = PopupPositioner.origin(
        near: CGPoint(x: -10, y: 40),
        panelSize: CGSize(width: 360, height: 200),
        visibleFrame: visibleFrame
    )

    #expect(origin.x == visibleFrame.maxX - 360 - 8)
    #expect(origin.y == visibleFrame.minY + 8)
}

@Test
func resizedPopupKeepsItsPositionUnlessItCrossesAnEdge() {
    let visibleFrame = CGRect(x: -1_280, y: 25, width: 1_280, height: 875)
    let size = CGSize(width: 360, height: 124)
    let visibleOrigin = CGPoint(x: -500, y: 450)
    let belowBottomEdge = CGPoint(x: -500, y: 10)

    #expect(PopupPositioner.constrainedOrigin(visibleOrigin, panelSize: size, visibleFrame: visibleFrame) == visibleOrigin)
    #expect(PopupPositioner.constrainedOrigin(belowBottomEdge, panelSize: size, visibleFrame: visibleFrame) ==
        CGPoint(x: -500, y: 33))
}

@MainActor
private func makePopupPanel(onClose: @escaping () -> Void = {}) -> PopupPanel {
    PopupPanel(
        contentRect: NSRect(x: 0, y: 0, width: 360, height: 200),
        contentView: NSView(),
        onClose: onClose
    )
}
