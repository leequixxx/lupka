import Testing

@testable import Lupka

@Test @MainActor
func firstCheckDoesNotTriggerSystemPermissionRequest() {
    var requestCount = 0
    let model = ScreenRecordingGuideModel(
        permission: ScreenCapturePermission(
            preflight: { false },
            request: {
                requestCount += 1
                return false
            }
        )
    )

    model.recheckAccess()

    #expect(model.state == .required)
    #expect(model.hasRequestedAccess == false)
    #expect(model.statusText.contains("Nothing has been captured yet"))
    #expect(requestCount == 0)
}

@Test @MainActor
func permissionRequestUpdatesGuideState() {
    let model = ScreenRecordingGuideModel(
        permission: ScreenCapturePermission(preflight: { false }, request: { true })
    )

    model.requestAccess()

    #expect(model.state == .granted)
    #expect(model.hasRequestedAccess)
    #expect(model.statusText.contains("relaunch Lupka"))
}

@Test @MainActor
func returningToGuideRechecksGrantAndRevocation() {
    var isGranted = false
    let model = ScreenRecordingGuideModel(
        permission: ScreenCapturePermission(preflight: { isGranted }, request: { false })
    )

    model.recheckAccess()
    #expect(model.state == .required)

    isGranted = true
    model.recheckAccess()
    #expect(model.state == .granted)

    isGranted = false
    model.recheckAccess()
    #expect(model.state == .required)
}

@Test
func instructionsCoverToggleAddAndDragPaths() {
    let older = ScreenRecordingInstructions.instructions(majorVersion: 14)
    let current = ScreenRecordingInstructions.instructions(majorVersion: 15)

    #expect(older.paneTitle == "Screen Recording")
    #expect(current.paneTitle == "Screen & System Audio Recording")
    for instructions in [older, current] {
        #expect(instructions.steps.contains("turn on Lupka"))
        #expect(instructions.steps.contains("Add (+)"))
        #expect(instructions.steps.contains("drag the app"))
    }
}
