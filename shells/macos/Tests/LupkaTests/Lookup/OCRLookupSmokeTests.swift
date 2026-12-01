import AppKit
import CoreGraphics
import Testing

@testable import Lupka

@Test @MainActor
func realVisionLookupSelectsKnownWordAndSourceLine() async throws {
    let image = try makeKnownTextImage()
    let display = CapturedDisplayFrame(
        image: image,
        displayID: 7,
        displayFrame: CGRect(x: 0, y: 0, width: image.width, height: image.height)
    )
    let recognizer = VisionTextRecognizer.warmingUp(recognitionLanguages: ["en-US"])
    let recognizedWords = try await recognizer.recognizeText(
        in: [display],
        recognitionLanguages: ["en-US"]
    )
    let recognizedTarget = try #require(
        recognizedWords.first { $0.text.lowercased() == "world" }
    )
    let capture = LookupCapture(
        displays: [display],
        pointer: CGPoint(
            x: recognizedTarget.boundingBox.midX,
            y: recognizedTarget.boundingBox.midY
        ),
        pointerDisplayID: 7
    )
    var selections: [WordSelection] = []
    let flow = OCRLookupFlow(
        recognitionLanguages: ["en-US"],
        recognizer: recognizer,
        onResult: { selection, _ in selections.append(selection) }
    )

    try await flow.lookup(capture)

    let selection = try #require(selections.first)
    #expect(selection.target.text == "world")
    #expect(selection.sourceLine == "hello world")
}

@MainActor
private func makeKnownTextImage() throws -> CGImage {
    let size = NSSize(width: 800, height: 200)
    let context = try #require(
        CGContext(
            data: nil,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    )
    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(origin: .zero, size: size))

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    "hello world".draw(
        at: NSPoint(x: 50, y: 60),
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 72),
            .foregroundColor: NSColor.black,
        ]
    )
    NSGraphicsContext.restoreGraphicsState()

    return try #require(context.makeImage())
}
