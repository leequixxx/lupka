import AppKit

@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let providerKeyAuthorizer: (() async throws -> Void)?
    private let onScreenRecordingSetup: (() -> Void)?
    private let onError: (Error) -> Void
    private var statusItem: NSStatusItem?
    private var authorizationItem: NSMenuItem?
    private var isAuthorizing = false

    init(
        providerKeyAuthorizer: (() async throws -> Void)?,
        onScreenRecordingSetup: (() -> Void)? = nil,
        onError: @escaping (Error) -> Void
    ) {
        self.providerKeyAuthorizer = providerKeyAuthorizer
        self.onScreenRecordingSetup = onScreenRecordingSetup
        self.onError = onError
    }

    func start() {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(
            systemSymbolName: "magnifyingglass",
            accessibilityDescription: "Lupka"
        )
        statusItem.button?.image?.isTemplate = true
        let menu = makeMenu()
        menu.delegate = self
        statusItem.menu = menu
        self.statusItem = statusItem
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        populate(menu)
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        populate(menu)
    }

    private func populate(_ menu: NSMenu) {
        if onScreenRecordingSetup != nil {
            let setupItem = NSMenuItem(
                title: L10n.text("Lupka Setup…"),
                action: #selector(openScreenRecordingSetup),
                keyEquivalent: ""
            )
            setupItem.target = self
            menu.addItem(setupItem)
            menu.addItem(.separator())
        }
        if providerKeyAuthorizer != nil {
            let authorizationItem = NSMenuItem(
                title: L10n.text("Authorize Provider Key…"),
                action: #selector(authorizeProviderKey),
                keyEquivalent: ""
            )
            authorizationItem.target = self
            authorizationItem.isEnabled = !isAuthorizing
            menu.addItem(authorizationItem)
            self.authorizationItem = authorizationItem
            menu.addItem(.separator())
        }
        let quitItem = NSMenuItem(
            title: L10n.text("Quit Lupka"),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        quitItem.target = NSApplication.shared
        menu.addItem(quitItem)
    }

    @objc private func openScreenRecordingSetup() {
        onScreenRecordingSetup?()
    }

    @objc private func authorizeProviderKey() {
        guard !isAuthorizing, let providerKeyAuthorizer else {
            return
        }
        isAuthorizing = true
        authorizationItem?.isEnabled = false
        Task {
            defer {
                isAuthorizing = false
                authorizationItem?.isEnabled = true
            }
            do {
                try await providerKeyAuthorizer()
                presentAuthorizationSuccess()
            } catch KeychainAPIKeyError.authorizationRequired {
                return
            } catch {
                onError(error)
            }
        }
    }

    private func presentAuthorizationSuccess() {
        let alert = NSAlert()
        alert.messageText = L10n.text("Provider Key Authorized")
        alert.informativeText = L10n.text("Lupka can now read the provider key for each translation.")
        alert.addButton(withTitle: L10n.text("OK"))
        NSApplication.shared.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
