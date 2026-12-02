import Foundation

@MainActor
protocol LookupFlow {
    func lookup(_ capture: LookupCapture) async throws
}

@MainActor
final class LookupCoordinator {
    private let capturer: any ScreenCapturing
    private let pointerLocator: any PointerLocating
    private let lookupFlow: any LookupFlow
    private let sourceApp: () -> String
    private let onError: (Error) -> Void
    private let popup: (any PopupDismissing)?
    private var isLookupInProgress = false

    init(
        capturer: any ScreenCapturing,
        pointerLocator: any PointerLocating,
        lookupFlow: any LookupFlow,
        sourceApp: @escaping () -> String = { "" },
        onError: @escaping (Error) -> Void,
        popup: (any PopupDismissing)? = nil
    ) {
        self.capturer = capturer
        self.pointerLocator = pointerLocator
        self.lookupFlow = lookupFlow
        self.sourceApp = sourceApp
        self.onError = onError
        self.popup = popup
    }

    func handleHotKey() async {
        if let popup, popup.isVisible {
            popup.dismiss()
            return
        }
        guard !isLookupInProgress else {
            return
        }
        isLookupInProgress = true
        defer { isLookupInProgress = false }

        do {
            let capturedSourceApp = sourceApp()
            let pointer = try pointerLocator.pointer()
            let displays = try await capturer.capture()
            guard displays.contains(where: { $0.displayID == pointer.displayID }) else {
                throw LookupCaptureError.pointerDisplayNotCaptured
            }
            let capture = LookupCapture(
                displays: displays,
                pointer: pointer.position,
                pointerDisplayID: pointer.displayID,
                sourceApp: capturedSourceApp
            )
            try await lookupFlow.lookup(capture)
        } catch {
            onError(error)
        }
    }
}
