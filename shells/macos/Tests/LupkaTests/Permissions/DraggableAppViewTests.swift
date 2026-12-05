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

    #expect(item.draggingFrame.size == CGSize(width: 320, height: 64))
    #expect(writer.writableTypes(for: NSPasteboard(name: .drag)).contains(.fileURL))
    #expect((writer as? NSURL)?.isFileURL == true)
    #expect((writer as? NSURL)?.path == appURL.path)
}
