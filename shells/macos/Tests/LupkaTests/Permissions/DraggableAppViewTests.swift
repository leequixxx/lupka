import AppKit
import Testing

@testable import Lupka

@Test @MainActor
func draggableAppPublishesInstalledAppFileURL() {
    let appURL = URL(fileURLWithPath: "/Applications/Lupka.app")

    let item = DraggableAppView.makeDraggingItem(
        appURL: appURL,
        frame: CGRect(x: 0, y: 0, width: 320, height: 64)
    )
    let writer = DraggableAppView.pasteboardWriter(appURL: appURL)

    #expect(item.draggingFrame == CGRect(x: 140, y: 12, width: 40, height: 40))
    #expect(writer.writableTypes(for: NSPasteboard(name: .drag)).contains(.fileURL))
    #expect((writer as? NSURL)?.isFileURL == true)
    #expect((writer as? NSURL)?.path == appURL.path)
}

@Test @MainActor
func draggableAppHandlesMouseEventsOverItsLabel() throws {
    let view = DraggableAppView(appURL: URL(fileURLWithPath: "/Applications/Lupka.app"))
    let root = NSView(frame: CGRect(x: 0, y: 0, width: 320, height: 64))
    view.frame = root.bounds
    root.addSubview(view)
    root.layoutSubtreeIfNeeded()

    let stack = try #require(view.subviews.first as? NSStackView)
    let label = try #require(stack.arrangedSubviews.last as? NSTextField)
    let point = label.convert(NSPoint(x: label.bounds.midX, y: label.bounds.midY), to: root)

    #expect(view.hitTest(point) === view)
    #expect(view.acceptsFirstMouse(for: nil))
}

@Test @MainActor
func draggableAppSetsHoverCursorWithoutAKeyWindow() throws {
    let controller = ScreenRecordingGuideViewController(
        appURL: URL(fileURLWithPath: "/Applications/Lupka.app"),
        actions: .init(close: {}, dragStarted: {}, dragEnded: { _ in })
    )
    let panel = ScreenRecordingGuidePanel(contentViewController: controller)
    defer { panel.close() }
    let stack = try #require(controller.view.subviews.compactMap { $0 as? NSStackView }.first)
    let card = try #require(stack.arrangedSubviews.compactMap { $0 as? DraggableAppView }.first)
    let trackingArea = try #require(card.trackingAreas.first)
    panel.orderFrontRegardless()
    #expect(!panel.isKeyWindow)
    #expect(panel.acceptsMouseMovedEvents)
    #expect(trackingArea.options.contains([.activeAlways, .mouseMoved, .mouseEnteredAndExited]))

    let event = try #require(NSEvent.mouseEvent(
        with: .mouseMoved,
        location: .zero,
        modifierFlags: [],
        timestamp: 0,
        windowNumber: panel.windowNumber,
        context: nil,
        eventNumber: 0,
        clickCount: 0,
        pressure: 0
    ))
    let originalCursor = NSCursor.current
    defer { originalCursor.set() }
    for _ in 0..<3 {
        card.mouseMoved(with: event)
        #expect(!panel.isKeyWindow)
        #expect(NSCursor.current == .openHand)
        card.mouseExited(with: event)
        #expect(panel.isVisible)
        #expect(!panel.isKeyWindow)
        #expect(NSCursor.current == .arrow)
    }
    card.mouseMoved(with: event)
    panel.orderOut(nil)
    #expect(!panel.isVisible)
    #expect(NSCursor.current == .arrow)
}
