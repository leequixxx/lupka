import CoreGraphics
import CoreText
import Foundation

extension VisionTextRecognizer {
    static func warmingUp(recognitionLanguages: [String]) -> VisionTextRecognizer {
        let performer = SystemVisionRequestPerformer()
        let warmupTask = Task.detached(priority: .utility) {
            VisionWarmup.run(recognitionLanguages: recognitionLanguages, performer: performer)
        }
        return VisionTextRecognizer(performer: performer, warmupTask: warmupTask)
    }
}

enum VisionWarmup {
    static func run(
        recognitionLanguages: [String],
        performer: any VisionRequestPerforming
    ) {
        let stopwatch = LookupStopwatch()
        do {
            let image = try makeImage()
            _ = try performer.perform(on: image, recognitionLanguages: recognitionLanguages)
            writeToConsole("Vision warmup completed in \(stopwatch.elapsedMilliseconds) ms.")
        } catch {
            writeToConsole("Vision warmup failed; the first lookup may take longer.")
        }
    }

    private static func makeImage() throws -> CGImage {
        let size = CGSize(width: 320, height: 100)
        guard let context = CGContext(
            data: nil,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw VisionWarmupError.imageContextUnavailable
        }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))

        let font = CTFontCreateWithName("Helvetica" as CFString, 48, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
        ]
        let text = NSAttributedString(string: "Vision warmup", attributes: attributes)
        let line = CTLineCreateWithAttributedString(text)
        context.textPosition = CGPoint(x: 16, y: 24)
        CTLineDraw(line, context)

        guard let image = context.makeImage() else {
            throw VisionWarmupError.imageCreationFailed
        }
        return image
    }
}

private enum VisionWarmupError: Error {
    case imageContextUnavailable
    case imageCreationFailed
}
