import Foundation

@MainActor
protocol LookupFlow {
    func lookup(_ capture: LookupCapture, onOCRPopupPresented: () -> Void) async throws
}

@MainActor
extension LookupFlow {
    func lookup(_ capture: LookupCapture) async throws {
        try await lookup(capture, onOCRPopupPresented: {})
    }
}

@MainActor
final class LookupCoordinator {
    private let capturer: any ScreenCapturing
    private let pointerLocator: any PointerLocating
    private let lookupFlow: any LookupFlow
    private let sourceApp: () -> String
    private let onError: (Error) -> Void
    private let onScreenRecordingDenied: (() -> Void)?
    private let popup: (any PopupDismissing)?
    private let onOCRPopupPresented: (UInt64) -> Void
    private let now: () -> UInt64
    private var isLookupInProgress = false

    init(
        capturer: any ScreenCapturing,
        pointerLocator: any PointerLocating,
        lookupFlow: any LookupFlow,
        sourceApp: @escaping () -> String = { "" },
        onError: @escaping (Error) -> Void,
        onScreenRecordingDenied: (() -> Void)? = nil,
        popup: (any PopupDismissing)? = nil,
        onOCRPopupPresented: @escaping (UInt64) -> Void = { _ in },
        now: @escaping () -> UInt64 = { DispatchTime.now().uptimeNanoseconds }
    ) {
        self.capturer = capturer
        self.pointerLocator = pointerLocator
        self.lookupFlow = lookupFlow
        self.sourceApp = sourceApp
        self.onError = onError
        self.onScreenRecordingDenied = onScreenRecordingDenied
        self.popup = popup
        self.onOCRPopupPresented = onOCRPopupPresented
        self.now = now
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
        let lookupStartedAt = now()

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
            try await lookupFlow.lookup(capture) {
                onOCRPopupPresented((now() - lookupStartedAt) / 1_000_000)
            }
        } catch ScreenCaptureError.permissionDenied {
            if let onScreenRecordingDenied {
                onScreenRecordingDenied()
            } else {
                onError(ScreenCaptureError.permissionDenied)
            }
        } catch {
            onError(error)
        }
    }
}
