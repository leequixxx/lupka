import AppKit
import LupkaCore
import SwiftUI

@MainActor
protocol PopupDismissing: AnyObject {
    var isVisible: Bool { get }
    func dismiss()
}

@MainActor
protocol PopupPresenting: PopupDismissing {
    func showLoading(for selection: WordSelection, in capture: LookupCapture, at pointer: CGPoint)
    func showTranslation(_ translation: LupkaCore.Translation)
    func showError(_ error: Error)
}

@MainActor
final class PopupController: PopupPresenting {
    typealias SaveHandler = (LookupCapture, WordSelection, LupkaCore.Translation) async throws -> PopupSaveOutcome

    private let saveHandler: SaveHandler?
    private let containsLemma: (String) -> Bool
    private let onScreenRecordingSetup: (() -> Void)?
    private var panel: PopupPanel?
    private(set) var model: PopupModel?
    private var escapeHotKey: CarbonHotKey?
    private var escapeMonitor: Any?

    init(
        saveHandler: SaveHandler? = nil,
        containsLemma: @escaping (String) -> Bool = { _ in false },
        onScreenRecordingSetup: (() -> Void)? = nil
    ) {
        self.saveHandler = saveHandler
        self.containsLemma = containsLemma
        self.onScreenRecordingSetup = onScreenRecordingSetup
    }

    var isVisible: Bool {
        panel?.isVisible == true
    }

    func refreshLanguage() {
        model?.refreshLanguage()
    }

    func showLoading(for selection: WordSelection, in capture: LookupCapture, at pointer: CGPoint) {
        let model = makeModel(selection: selection, capture: capture)
        present(model, near: appKitPoint(fromCoreGraphicsPoint: pointer))
    }

    func showTranslation(_ translation: LupkaCore.Translation) {
        guard isVisible else {
            return
        }
        model?.showTranslation(translation)
    }

    func showAuthorizationRequired(using authorizationHandler: @escaping PopupModel.AuthorizationHandler) {
        guard isVisible else {
            return
        }
        model?.showAuthorizationRequired(using: authorizationHandler)
    }

    func showError(_ error: Error) {
        if case ScreenCaptureError.permissionDenied = error, let onScreenRecordingSetup {
            let model = makeModel()
            model.showScreenRecordingRequired(using: onScreenRecordingSetup)
            present(model, near: NSEvent.mouseLocation)
            return
        }
        if let model, isVisible {
            model.showError(error)
            return
        }

        let model = makeModel()
        present(model, near: NSEvent.mouseLocation)
        model.showError(error)
    }

    func dismiss() {
        escapeHotKey?.stop()
        escapeHotKey = nil
        if let escapeMonitor {
            NSEvent.removeMonitor(escapeMonitor)
            self.escapeMonitor = nil
        }
        model?.invalidate()
        model = nil
        panel?.close()
        panel = nil
    }

    private func makeModel(
        selection: WordSelection? = nil,
        capture: LookupCapture? = nil
    ) -> PopupModel {
        let popupSaveHandler: PopupModel.SaveHandler?
        if let capture, let saveHandler = self.saveHandler {
            popupSaveHandler = { selection, translation in
                try await saveHandler(capture, selection, translation)
            }
        } else {
            popupSaveHandler = nil
        }
        return PopupModel(
            selection: selection,
            saveHandler: popupSaveHandler,
            containsLemma: containsLemma,
            onDismiss: { [weak self] dismissedModel in
                guard self?.model === dismissedModel else {
                    return
                }
                self?.dismiss()
            }
        )
    }

    private func present(_ model: PopupModel, near pointer: CGPoint) {
        dismiss()
        self.model = model

        let contentView = PopupHostingView(rootView: PopupView(model: model))
        contentView.frame = NSRect(origin: .zero, size: contentView.fittingSize)
        let panel = PopupPanel(
            contentRect: contentView.frame,
            contentView: contentView,
            onClose: { [weak self] in
                self?.dismiss()
            }
        )
        if model.state == .screenRecordingRequired {
            panel.becomesKeyOnlyIfNeeded = false
        }
        self.panel = panel
        let escapeHotKey = CarbonHotKey(definition: .escape) { [weak self] in
            self?.dismiss()
        }
        self.escapeHotKey = escapeHotKey
        do {
            try escapeHotKey.start()
        } catch {
            self.escapeHotKey = nil
            escapeMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 53 else {
                    return
                }
                Task { @MainActor in
                    self?.dismiss()
                }
            }
        }
        panel.show(near: pointer)
    }

    private func appKitPoint(fromCoreGraphicsPoint point: CGPoint) -> CGPoint {
        guard let primaryScreen = NSScreen.screens.first else {
            return NSEvent.mouseLocation
        }
        return DisplayCoordinateConverter.appKitPoint(
            fromCoreGraphicsPoint: point,
            primaryScreenHeight: primaryScreen.frame.height
        )
    }
}

private final class PopupHostingView: NSHostingView<PopupView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        rootView.model.state == .screenRecordingRequired || super.acceptsFirstMouse(for: event)
    }
}
