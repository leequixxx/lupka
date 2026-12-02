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
        "The display under the pointer is not enabled for capture. Enable that display or move the pointer to an enabled display."
    }
}
