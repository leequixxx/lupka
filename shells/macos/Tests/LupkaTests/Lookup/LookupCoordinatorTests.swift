import CoreGraphics
import Testing

@testable import Lupka

@MainActor
final class StubCapturer: ScreenCapturing {
    private let result: Result<[CapturedDisplayFrame], Error>
    private(set) var callCount = 0

    init(result: Result<[CapturedDisplayFrame], Error>) {
        self.result = result
    }

    func capture() async throws -> [CapturedDisplayFrame] {
        callCount += 1
        return try result.get()
    }
}

@MainActor
final class SequenceCapturer: ScreenCapturing {
    private var results: [Result<[CapturedDisplayFrame], Error>]
    private(set) var callCount = 0

    init(results: [Result<[CapturedDisplayFrame], Error>]) {
        self.results = results
    }

    func capture() async throws -> [CapturedDisplayFrame] {
        callCount += 1
        guard !results.isEmpty else {
            throw ScreenCaptureError.displayNotFound
        }
        return try results.removeFirst().get()
    }
}

@MainActor
final class StubPointerLocator: PointerLocating {
    var snapshot: PointerSnapshot

    init(displayID: CGDirectDisplayID, position: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        snapshot = PointerSnapshot(position: position, displayID: displayID)
    }

    func pointer() throws -> PointerSnapshot {
        snapshot
    }
}

@MainActor
final class RecordingLookupFlow: LookupFlow {
    private(set) var captures: [LookupCapture] = []

    func lookup(_ capture: LookupCapture, onOCRPopupPresented: () -> Void) async throws {
        captures.append(capture)
        onOCRPopupPresented()
    }
}

@MainActor
final class StubPopup: PopupDismissing {
    private(set) var isVisible: Bool
    private(set) var dismissalCount = 0

    init(isVisible: Bool) {
        self.isVisible = isVisible
    }

    func dismiss() {
        dismissalCount += 1
        isVisible = false
    }
}

@Test @MainActor
func repeatedHotKeyDismissesPopupWithoutStartingAnotherLookup() async throws {
    let capturer = StubCapturer(result: .success([try makeDisplay(displayID: 7)]))
    let lookupFlow = RecordingLookupFlow()
    let popup = StubPopup(isVisible: true)
    let coordinator = LookupCoordinator(
        capturer: capturer,
        pointerLocator: StubPointerLocator(displayID: 7),
        lookupFlow: lookupFlow,
        onError: { _ in Issue.record("Unexpected lookup error") },
        popup: popup
    )

    await coordinator.handleHotKey()

    #expect(popup.dismissalCount == 1)
    #expect(popup.isVisible == false)
    #expect(capturer.callCount == 0)
    #expect(lookupFlow.captures.isEmpty)

    await coordinator.handleHotKey()

    #expect(capturer.callCount == 1)
    #expect(lookupFlow.captures.count == 1)
}

@Test @MainActor
func coordinatorPassesDisplayFramesAndPointerToLookupFlow() async throws {
    let displays = [
        try makeDisplay(displayID: 7),
        try makeDisplay(displayID: 8, x: 1_440),
    ]
    let capturer = StubCapturer(result: .success(displays))
    let lookupFlow = RecordingLookupFlow()
    let coordinator = LookupCoordinator(
        capturer: capturer,
        pointerLocator: StubPointerLocator(displayID: 7),
        lookupFlow: lookupFlow,
        onError: { _ in Issue.record("Unexpected capture error") }
    )

    await coordinator.handleHotKey()

    #expect(capturer.callCount == 1)
    #expect(lookupFlow.captures.count == 1)
    #expect(lookupFlow.captures.first?.pointerDisplayID == 7)
    #expect(lookupFlow.captures.first?.displays.map(\.displayID) == [7, 8])
}

@Test @MainActor
func coordinatorReportsCaptureErrorsAndRecovers() async {
    let capturer = StubCapturer(result: .failure(ScreenCaptureError.permissionDenied))
    let lookupFlow = RecordingLookupFlow()
    var reportedMessages: [String] = []
    let coordinator = LookupCoordinator(
        capturer: capturer,
        pointerLocator: StubPointerLocator(displayID: 7),
        lookupFlow: lookupFlow,
        onError: { reportedMessages.append($0.localizedDescription) }
    )

    await coordinator.handleHotKey()
    await coordinator.handleHotKey()

    #expect(capturer.callCount == 2)
    #expect(lookupFlow.captures.isEmpty)
    #expect(reportedMessages.count == 2)
    #expect(reportedMessages.first?.contains("setup window") == true)
    #expect(reportedMessages.first?.contains("Screen Recording") == true)
}

@Test @MainActor
func coordinatorRoutesDeniedScreenRecordingToSetup() async {
    let capturer = StubCapturer(result: .failure(ScreenCaptureError.permissionDenied))
    var setupRequestCount = 0
    let coordinator = LookupCoordinator(
        capturer: capturer,
        pointerLocator: StubPointerLocator(displayID: 7),
        lookupFlow: RecordingLookupFlow(),
        onError: { Issue.record("Unexpected lookup error: \($0)") },
        onScreenRecordingDenied: { setupRequestCount += 1 }
    )

    await coordinator.handleHotKey()

    #expect(setupRequestCount == 1)
}

@Test @MainActor
func resumeUsesOriginalPointerAndSourceAppAfterPermissionGrant() async throws {
    let originalPointer = PointerSnapshot(position: CGPoint(x: 120, y: 240), displayID: 7)
    let pointerLocator = StubPointerLocator(displayID: 7)
    pointerLocator.snapshot = originalPointer
    let capturer = SequenceCapturer(
        results: [
            .failure(ScreenCaptureError.permissionDenied),
            .success([try makeDisplay(displayID: 7)]),
        ]
    )
    let lookupFlow = RecordingLookupFlow()
    var sourceApp = "Original Game"
    var denialCount = 0
    let coordinator = LookupCoordinator(
        capturer: capturer,
        pointerLocator: pointerLocator,
        lookupFlow: lookupFlow,
        sourceApp: { sourceApp },
        onError: { Issue.record("Unexpected lookup error: \($0)") },
        onScreenRecordingDenied: { denialCount += 1 }
    )

    await coordinator.handleHotKey()
    sourceApp = "System Settings"
    pointerLocator.snapshot = PointerSnapshot(position: CGPoint(x: 900, y: 500), displayID: 7)
    await coordinator.resumeLookup()

    #expect(denialCount == 1)
    #expect(capturer.callCount == 2)
    #expect(lookupFlow.captures.count == 1)
    #expect(lookupFlow.captures.first?.pointer == originalPointer.position)
    #expect(lookupFlow.captures.first?.pointerDisplayID == originalPointer.displayID)
    #expect(lookupFlow.captures.first?.sourceApp == "Original Game")
}

@Test @MainActor
func coordinatorRejectsLookupWhenPointerDisplayIsNotCaptured() async throws {
    let capturer = StubCapturer(result: .success([try makeDisplay(displayID: 8)]))
    let lookupFlow = RecordingLookupFlow()
    var reportedMessages: [String] = []
    let coordinator = LookupCoordinator(
        capturer: capturer,
        pointerLocator: StubPointerLocator(displayID: 7),
        lookupFlow: lookupFlow,
        onError: { reportedMessages.append($0.localizedDescription) }
    )

    await coordinator.handleHotKey()

    #expect(lookupFlow.captures.isEmpty)
    #expect(reportedMessages == [LookupCaptureError.pointerDisplayNotCaptured.localizedDescription])
}

@Test @MainActor
func coordinatorCapturesSourceAppAtLookupTime() async throws {
    let lookupFlow = RecordingLookupFlow()
    var sourceApp = "Original Game"
    let coordinator = LookupCoordinator(
        capturer: StubCapturer(result: .success([try makeDisplay(displayID: 7)])),
        pointerLocator: StubPointerLocator(displayID: 7),
        lookupFlow: lookupFlow,
        sourceApp: { sourceApp },
        onError: { Issue.record("Unexpected capture error: \($0)") }
    )

    await coordinator.handleHotKey()
    sourceApp = "Other Application"

    #expect(lookupFlow.captures.first?.sourceApp == "Original Game")
}

@Test @MainActor
func coordinatorReportsHotKeyToOCRPopupLatency() async throws {
    var timestamps: [UInt64] = [5_000_000_000, 5_287_000_000]
    var durations: [UInt64] = []
    let coordinator = LookupCoordinator(
        capturer: StubCapturer(result: .success([try makeDisplay(displayID: 7)])),
        pointerLocator: StubPointerLocator(displayID: 7),
        lookupFlow: RecordingLookupFlow(),
        onError: { Issue.record("Unexpected lookup error: \($0)") },
        onOCRPopupPresented: { durations.append($0) },
        now: { timestamps.removeFirst() }
    )

    await coordinator.handleHotKey()

    #expect(durations == [287])
    #expect(timestamps.isEmpty)
}

private func makeDisplay(
    displayID: CGDirectDisplayID,
    x: CGFloat = 0
) throws -> CapturedDisplayFrame {
    CapturedDisplayFrame(
        image: try makeImage(width: 2, height: 2),
        displayID: displayID,
        displayFrame: CGRect(x: x, y: 0, width: 1_440, height: 900)
    )
}
