import CoreGraphics

struct DisplayCoordinateConverter {
    let displayFrame: CGRect
    let imageSize: CGSize

    static func coreGraphicsPoint(
        fromAppKitPoint point: CGPoint,
        primaryScreenHeight: CGFloat
    ) -> CGPoint {
        // AppKit measures Y upward from the primary display; global CG measures Y downward.
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    static func appKitPoint(
        fromCoreGraphicsPoint point: CGPoint,
        primaryScreenHeight: CGFloat
    ) -> CGPoint {
        // Global CG measures Y downward; AppKit measures Y upward from the primary display.
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    func imagePoint(forDesktopPoint point: CGPoint) -> CGPoint? {
        guard displayFrame.contains(point) else {
            return nil
        }

        // Remove the global CG display origin, then scale local CG points into image pixels.
        let pointInDisplay = CGPoint(
            x: point.x - displayFrame.minX,
            y: point.y - displayFrame.minY
        )
        return CGPoint(
            x: pointInDisplay.x * imageSize.width / displayFrame.width,
            y: pointInDisplay.y * imageSize.height / displayFrame.height
        )
    }

    func visionRegionOfInterest(forDesktopRect rect: CGRect) -> CGRect {
        // Convert global CG top-left coordinates into Vision's normalized bottom-left region.
        let localRect = rect.offsetBy(dx: -displayFrame.minX, dy: -displayFrame.minY)
        return CGRect(
            x: localRect.minX / displayFrame.width,
            y: 1 - localRect.maxY / displayFrame.height,
            width: localRect.width / displayFrame.width,
            height: localRect.height / displayFrame.height
        )
    }

    func desktopPoint(forImagePoint point: CGPoint) -> CGPoint {
        // Scale image pixels into local CG points, then add the global CG display origin.
        CGPoint(
            x: displayFrame.minX + point.x * displayFrame.width / imageSize.width,
            y: displayFrame.minY + point.y * displayFrame.height / imageSize.height
        )
    }

    func imageRect(fromVisionNormalizedRect rect: CGRect) -> CGRect {
        // Vision normalizes both axes and measures Y upward; captured images use pixels with Y downward.
        CGRect(
            x: rect.minX * imageSize.width,
            y: (1 - rect.maxY) * imageSize.height,
            width: rect.width * imageSize.width,
            height: rect.height * imageSize.height
        )
    }

    func desktopRect(forImageRect rect: CGRect) -> CGRect {
        // Scale the rectangle into CG points and locate its origin in the global display frame.
        let origin = desktopPoint(forImagePoint: rect.origin)
        return CGRect(
            x: origin.x,
            y: origin.y,
            width: rect.width * displayFrame.width / imageSize.width,
            height: rect.height * displayFrame.height / imageSize.height
        )
    }
}
