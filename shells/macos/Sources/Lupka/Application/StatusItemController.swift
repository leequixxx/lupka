import AppKit

@MainActor
final class StatusItemController: NSObject {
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
        statusItem.menu = makeMenu()
        self.statusItem = statusItem
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        if onScreenRecordingSetup != nil {
            let setupItem = NSMenuItem(
                title: "Screen Recording Setup…",
                action: #selector(openScreenRecordingSetup),
                keyEquivalent: ""
            )
            setupItem.target = self
            menu.addItem(setupItem)
            menu.addItem(.separator())
        }
        if providerKeyAuthorizer != nil {
            let authorizationItem = NSMenuItem(
                title: "Authorize Provider Key…",
                action: #selector(authorizeProviderKey),
                keyEquivalent: ""
            )
            authorizationItem.target = self
            menu.addItem(authorizationItem)
            self.authorizationItem = authorizationItem
            menu.addItem(.separator())
        }
        let quitItem = NSMenuItem(
            title: "Quit Lupka",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        quitItem.target = NSApplication.shared
        menu.addItem(quitItem)
        return menu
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
        alert.messageText = "Provider Key Authorized"
        alert.informativeText = "Lupka can now read the provider key for each translation."
        alert.addButton(withTitle: "OK")
        NSApplication.shared.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
