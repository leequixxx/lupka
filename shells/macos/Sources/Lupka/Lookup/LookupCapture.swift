import CoreGraphics
import Foundation

struct LookupCapture {
    let displays: [CapturedDisplayFrame]
    let pointer: CGPoint
    let pointerDisplayID: CGDirectDisplayID
    let sourceApp: String

    init(
        displays: [CapturedDisplayFrame],
        pointer: CGPoint,
        pointerDisplayID: CGDirectDisplayID,
        sourceApp: String = ""
    ) {
        self.displays = displays
        self.pointer = pointer
        self.pointerDisplayID = pointerDisplayID
        self.sourceApp = sourceApp
    }

    var desktopFrame: CGRect {
        displays.reduce(CGRect.null) { desktopFrame, display in
            desktopFrame.union(display.displayFrame)
        }
    }

    var pointerInImage: CGPoint? {
        imagePoint(forDesktopPoint: pointer, displayID: pointerDisplayID)
    }

    func imagePoint(forDesktopPoint point: CGPoint, displayID: CGDirectDisplayID) -> CGPoint? {
        coordinateConverter(for: displayID)?.imagePoint(forDesktopPoint: point)
    }

    func desktopPoint(forImagePoint point: CGPoint, displayID: CGDirectDisplayID) -> CGPoint? {
        coordinateConverter(for: displayID)?.desktopPoint(forImagePoint: point)
    }

    func desktopRect(forImageRect rect: CGRect, displayID: CGDirectDisplayID) -> CGRect? {
        coordinateConverter(for: displayID)?.desktopRect(forImageRect: rect)
    }

    func textRecognitionRegion(aroundPointerWithSize size: CGSize) -> TextRecognitionRegion? {
        guard let display = displays.first(where: { $0.displayID == pointerDisplayID }),
              display.displayFrame.contains(pointer) else {
            return nil
        }
        let frame = display.displayFrame
        let width = min(size.width, frame.width)
        let height = min(size.height, frame.height)
        let origin = CGPoint(
            x: min(max(pointer.x - width / 2, frame.minX), frame.maxX - width),
            y: min(max(pointer.y - height / 2, frame.minY), frame.maxY - height)
        )
        return TextRecognitionRegion(
            displayID: pointerDisplayID,
            desktopRect: CGRect(origin: origin, size: CGSize(width: width, height: height))
        )
    }

    private func coordinateConverter(for displayID: CGDirectDisplayID) -> DisplayCoordinateConverter? {
        guard let display = displays.first(where: { $0.displayID == displayID }) else {
            return nil
        }
        return DisplayCoordinateConverter(
            displayFrame: display.displayFrame,
            imageSize: CGSize(
                width: CGFloat(display.image.width),
                height: CGFloat(display.image.height)
            )
        )
    }
}

enum LookupCaptureError: LocalizedError {
    case pointerDisplayNotCaptured

    var errorDescription: String? {
        L10n.text("The display under the pointer is not enabled for capture. Enable that display or move the pointer to an enabled display.")
    }
}
