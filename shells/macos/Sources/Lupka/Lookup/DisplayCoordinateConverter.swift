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

    func desktopPoint(forImagePoint point: CGPoint) -> CGPoint {
        // Scale image pixels into local CG points, then add the global CG display origin.
        CGPoint(
            x: displayFrame.minX + point.x * displayFrame.width / imageSize.width,
            y: displayFrame.minY + point.y * displayFrame.height / imageSize.height
        )
    }
}
