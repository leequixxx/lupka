import Testing

@testable import Lupka

@Test @MainActor
func deniedCaptureDoesNotTriggerSystemPermissionRequest() async {
    var requestCount = 0
    let permission = ScreenCapturePermission(
        preflight: { false },
        request: {
            requestCount += 1
            return false
        }
    )
    let service = ScreenCaptureService(permission: permission)

    await #expect(throws: ScreenCaptureError.permissionDenied) {
        try await service.capture()
    }
    #expect(requestCount == 0)
}
