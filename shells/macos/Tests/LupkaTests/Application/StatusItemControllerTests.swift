import AppKit
import Testing

@testable import Lupka

@Test @MainActor
func statusMenuOffersScreenRecordingSetup() throws {
    var setupCount = 0
    let controller = StatusItemController(
        providerKeyAuthorizer: nil,
        onScreenRecordingSetup: { setupCount += 1 },
        onError: { _ in }
    )

    let menu = controller.makeMenu()
    let setupItem = try #require(menu.items.first { $0.title == "Screen Recording Setup…" })
    _ = setupItem.target?.perform(setupItem.action)

    #expect(setupCount == 1)
}
