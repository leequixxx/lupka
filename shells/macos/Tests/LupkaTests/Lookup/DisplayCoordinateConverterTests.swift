import CoreGraphics
import Testing

@testable import Lupka

@Test @MainActor
func appKitPointerConvertsToTopLeftCoordinates() {
    let primaryDisplayPoint = DisplayCoordinateConverter.coreGraphicsPoint(
        fromAppKitPoint: CGPoint(x: 100, y: 100),
        primaryScreenHeight: 1_080
    )
    let displayAbovePoint = DisplayCoordinateConverter.coreGraphicsPoint(
        fromAppKitPoint: CGPoint(x: 100, y: 1_200),
        primaryScreenHeight: 1_080
    )

    #expect(primaryDisplayPoint == CGPoint(x: 100, y: 980))
    #expect(displayAbovePoint == CGPoint(x: 100, y: -120))
    #expect(
        DisplayCoordinateConverter.appKitPoint(
            fromCoreGraphicsPoint: primaryDisplayPoint,
            primaryScreenHeight: 1_080
        ) == CGPoint(x: 100, y: 100)
    )
    #expect(
        DisplayCoordinateConverter.appKitPoint(
            fromCoreGraphicsPoint: displayAbovePoint,
            primaryScreenHeight: 1_080
        ) == CGPoint(x: 100, y: 1_200)
    )
}

@Test
func retinaDisplayPointsRoundTripThroughGlobalCoordinates() {
    let converter = DisplayCoordinateConverter(
        displayFrame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
        imageSize: CGSize(width: 2_880, height: 1_800)
    )
    let desktopPoint = CGPoint(x: 720, y: 450)
    let imagePoint = CGPoint(x: 1_440, y: 900)

    #expect(converter.imagePoint(forDesktopPoint: desktopPoint) == imagePoint)
    #expect(converter.desktopPoint(forImagePoint: imagePoint) == desktopPoint)
}

@Test
func nonRetinaSecondaryDisplayPointsPreserveDisplayOrigin() {
    let converter = DisplayCoordinateConverter(
        displayFrame: CGRect(x: -1_280, y: 0, width: 1_280, height: 1_024),
        imageSize: CGSize(width: 1_280, height: 1_024)
    )
    let desktopPoint = CGPoint(x: -640, y: 512)
    let imagePoint = CGPoint(x: 640, y: 512)

    #expect(converter.imagePoint(forDesktopPoint: desktopPoint) == imagePoint)
    #expect(converter.desktopPoint(forImagePoint: imagePoint) == desktopPoint)
}

@Test
func displayAbovePrimaryPointsPreserveNegativeOrigin() {
    let converter = DisplayCoordinateConverter(
        displayFrame: CGRect(x: 0, y: -900, width: 1_440, height: 900),
        imageSize: CGSize(width: 1_440, height: 900)
    )
    let desktopPoint = CGPoint(x: 720, y: -450)
    let imagePoint = CGPoint(x: 720, y: 450)

    #expect(converter.imagePoint(forDesktopPoint: desktopPoint) == imagePoint)
    #expect(converter.desktopPoint(forImagePoint: imagePoint) == desktopPoint)
}

@Test
func imagePointRejectsPointOutsideDisplay() {
    let converter = DisplayCoordinateConverter(
        displayFrame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
        imageSize: CGSize(width: 1_440, height: 900)
    )

    #expect(converter.imagePoint(forDesktopPoint: CGPoint(x: -1, y: 100)) == nil)
}

@Test
func visionRegionOfInterestUsesDisplayOriginAndBottomLeftCoordinates() {
    let converter = DisplayCoordinateConverter(
        displayFrame: CGRect(x: -1_280, y: 0, width: 1_280, height: 1_024),
        imageSize: CGSize(width: 1_280, height: 1_024)
    )

    let region = converter.visionRegionOfInterest(
        forDesktopRect: CGRect(x: -1_152, y: 128, width: 640, height: 256)
    )

    #expect(region == CGRect(x: 0.1, y: 0.625, width: 0.5, height: 0.25))
}

@Test
func visionRectangleConvertsToRetinaImagePixels() {
    let converter = DisplayCoordinateConverter(
        displayFrame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
        imageSize: CGSize(width: 2_880, height: 1_800)
    )
    let visionRect = CGRect(x: 0.25, y: 0.2, width: 0.5, height: 0.1)

    #expect(
        converter.imageRect(fromVisionNormalizedRect: visionRect)
            == CGRect(x: 720, y: 1_260, width: 1_440, height: 180)
    )
}

@Test
func visionRectangleConvertsToNonRetinaImagePixels() {
    let converter = DisplayCoordinateConverter(
        displayFrame: CGRect(x: -1_280, y: 0, width: 1_280, height: 1_024),
        imageSize: CGSize(width: 1_280, height: 1_024)
    )
    let visionRect = CGRect(x: 0.125, y: 0.625, width: 0.25, height: 0.125)

    #expect(
        converter.imageRect(fromVisionNormalizedRect: visionRect)
            == CGRect(x: 160, y: 256, width: 320, height: 128)
    )
}

@Test
func imageRectangleConvertsToGlobalDisplayCoordinates() {
    let converter = DisplayCoordinateConverter(
        displayFrame: CGRect(x: -1_440, y: -900, width: 1_440, height: 900),
        imageSize: CGSize(width: 2_880, height: 1_800)
    )
    let imageRect = CGRect(x: 720, y: 450, width: 1_440, height: 900)

    #expect(
        converter.desktopRect(forImageRect: imageRect)
            == CGRect(x: -1_080, y: -675, width: 720, height: 450)
    )
}

@Test
func independentHorizontalAndVerticalScalesApplyToAllConversions() {
    let converter = DisplayCoordinateConverter(
        displayFrame: CGRect(x: 10, y: 20, width: 1_000, height: 500),
        imageSize: CGSize(width: 2_000, height: 1_500)
    )
    let desktopPoint = CGPoint(x: 110, y: 70)
    let imagePoint = CGPoint(x: 200, y: 150)

    #expect(converter.imagePoint(forDesktopPoint: desktopPoint) == imagePoint)
    #expect(converter.desktopPoint(forImagePoint: imagePoint) == desktopPoint)
    #expect(
        converter.imageRect(
            fromVisionNormalizedRect: CGRect(x: 0.125, y: 0.25, width: 0.25, height: 0.5)
        ) == CGRect(x: 250, y: 375, width: 500, height: 750)
    )
    #expect(
        converter.desktopRect(
            forImageRect: CGRect(x: 200, y: 150, width: 600, height: 600)
        ) == CGRect(x: 110, y: 70, width: 300, height: 200)
    )
}
