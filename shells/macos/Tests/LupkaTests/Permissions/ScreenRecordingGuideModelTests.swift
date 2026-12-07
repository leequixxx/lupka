import Testing

@testable import Lupka

@Test @MainActor
func guidePreflightReportsDeniedState() {
    let model = ScreenRecordingGuideModel(
        permission: ScreenCapturePermission(preflight: { false })
    )

    model.recheckAccess()

    #expect(model.state == .required)
}

@Test @MainActor
func returningToGuideRechecksGrantAndRevocation() {
    var isGranted = false
    let model = ScreenRecordingGuideModel(
        permission: ScreenCapturePermission(preflight: { isGranted })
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
        #expect(instructions.steps.contains("Turn on Lupka"))
        #expect(instructions.steps.contains("click +"))
        #expect(instructions.steps.contains("drag Lupka"))
        #expect(!instructions.steps.contains(instructions.paneTitle))
    }
}
