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
