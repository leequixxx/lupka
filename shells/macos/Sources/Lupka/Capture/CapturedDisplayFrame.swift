import CoreGraphics

struct DisplayGeometry: Equatable {
    let displayID: CGDirectDisplayID
    let displayFrame: CGRect
}

struct CapturedDisplayFrame: Sendable {
    let image: CGImage
    let displayID: CGDirectDisplayID
    let displayFrame: CGRect
}
