import Foundation
import ScreenCaptureKit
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

@Test @MainActor
func screenCaptureKitDenialMapsToScreenRecordingSetup() {
    let error = NSError(domain: SCStreamError.errorDomain, code: SCStreamError.Code.userDeclined.rawValue)

    #expect(ScreenCaptureService.mapCaptureError(error) as? ScreenCaptureError == .permissionDenied)
}

@Test @MainActor
func captureKeepsUnrelatedErrors() {
    let errors = [
        NSError(domain: SCStreamError.errorDomain, code: SCStreamError.Code.failedToStart.rawValue),
        NSError(domain: NSCocoaErrorDomain, code: SCStreamError.Code.userDeclined.rawValue),
    ]

    for error in errors {
        #expect(ScreenCaptureService.mapCaptureError(error) as NSError === error)
    }
}

@Test @MainActor
func deniedCaptureOverridesPositivePreflightUntilFreshEvidence() {
    var isGranted = true
    let permission = ScreenCapturePermission(preflight: { isGranted })

    permission.recordCaptureDenied()
    #expect(permission.preflight())
    #expect(!permission.hasAccess())
    permission.recordCaptureSucceeded()
    #expect(permission.hasAccess())

    permission.recordCaptureDenied()
    isGranted = false
    #expect(!permission.hasAccess())
    isGranted = true
    #expect(permission.hasAccess())
}
