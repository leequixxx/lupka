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
    private var pendingLookup: PendingLookup?

    private struct PendingLookup {
        let sourceApp: String
        let pointer: PointerSnapshot
    }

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
            pendingLookup = nil
            return
        }
        guard !isLookupInProgress else {
            return
        }

        let pending: PendingLookup
        do {
            pending = PendingLookup(sourceApp: sourceApp(), pointer: try pointerLocator.pointer())
        } catch {
            onError(error)
            return
        }
        await performLookup(pending)
    }

    func resumeLookup() async {
        guard !isLookupInProgress, let pendingLookup else {
            return
        }
        await performLookup(pendingLookup)
    }

    private func performLookup(_ pending: PendingLookup) async {
        isLookupInProgress = true
        defer { isLookupInProgress = false }
        let lookupStartedAt = now()

        do {
            let displays = try await capturer.capture()
            guard displays.contains(where: { $0.displayID == pending.pointer.displayID }) else {
                throw LookupCaptureError.pointerDisplayNotCaptured
            }
            let capture = LookupCapture(
                displays: displays,
                pointer: pending.pointer.position,
                pointerDisplayID: pending.pointer.displayID,
                sourceApp: pending.sourceApp
            )
            try await lookupFlow.lookup(capture) {
                onOCRPopupPresented((now() - lookupStartedAt) / 1_000_000)
            }
            pendingLookup = nil
        } catch ScreenCaptureError.permissionDenied {
            pendingLookup = pending
            if let onScreenRecordingDenied {
                onScreenRecordingDenied()
            } else {
                onError(ScreenCaptureError.permissionDenied)
            }
        } catch {
            pendingLookup = nil
            onError(error)
        }
    }
}
