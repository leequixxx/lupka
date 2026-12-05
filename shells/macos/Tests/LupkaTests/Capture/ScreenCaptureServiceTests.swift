import Testing

@testable import Lupka

@Test @MainActor
func deniedCaptureStopsBeforeScreenCapture() async {
    let service = ScreenCaptureService(
        permission: ScreenCapturePermission(preflight: { false })
    )

    await #expect(throws: ScreenCaptureError.permissionDenied) {
        try await service.capture()
    }
}
