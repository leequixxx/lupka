import AppKit
import CoreGraphics
import Foundation
import ImageIO
import LupkaCore
import UniformTypeIdentifiers

enum BacklogImageError: LocalizedError {
    case displayNotCaptured
    case cropFailed
    case pngDestinationUnavailable
    case pngWriteFailed

    var errorDescription: String? {
        switch self {
        case .displayNotCaptured:
            "The captured frame for the selected word is no longer available."
        case .cropFailed:
            "Lupka could not crop the selected word from the captured frame."
        case .pngDestinationUnavailable:
            "Lupka could not prepare the backlog image for writing."
        case .pngWriteFailed:
            "Lupka could not write the backlog image."
        }
    }
}

@MainActor
struct MarkdownBacklog {
    let backlogURL: URL
    let imagesDirectoryURL: URL
    let sourceApp: () -> String
    let timestamp: () -> String

    init(
        backlogURL: URL,
        imagesDirectoryURL: URL,
        sourceApp: @escaping () -> String = {
            NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
        },
        timestamp: @escaping () -> String = {
            ISO8601DateFormatter().string(from: Date())
        }
    ) {
        self.backlogURL = backlogURL
        self.imagesDirectoryURL = imagesDirectoryURL
        self.sourceApp = sourceApp
        self.timestamp = timestamp
    }

    func contains(lemma: String) throws -> Bool {
        try markdownSinkContains(path: backlogURL.path, lemma: lemma)
    }

    func save(
        capture: LookupCapture,
        selection: WordSelection,
        translation: LupkaCore.Translation
    ) throws -> PopupSaveOutcome {
        guard try !contains(lemma: translation.lemma) else {
            return .alreadySaved
        }

        let imagePath = try BacklogImageWriter.write(
            capture: capture,
            selection: selection,
            imagesDirectoryURL: imagesDirectoryURL,
            lemma: translation.lemma
        )
        let entry = LookupEntry(
            lemma: translation.lemma,
            translation: translation.translation,
            partOfSpeech: translation.partOfSpeech,
            note: translation.note,
            context: selection.sourceLine,
            sourceApp: sourceApp(),
            imagePath: imagePath,
            timestamp: timestamp()
        )
        switch try markdownSinkAdd(path: backlogURL.path, entry: entry) {
        case .added:
            return .saved
        case .duplicate:
            return .alreadySaved
        }
    }
}

private enum BacklogImageWriter {
    static func write(
        capture: LookupCapture,
        selection: WordSelection,
        imagesDirectoryURL: URL,
        lemma: String
    ) throws -> String {
        let word = selection.target
        guard let display = capture.displays.first(where: { $0.displayID == word.displayID }) else {
            throw BacklogImageError.displayNotCaptured
        }
        let crop = try wordCropRect(
            word: ImageRect(
                x: word.boundingBox.minX,
                y: word.boundingBox.minY,
                width: word.boundingBox.width,
                height: word.boundingBox.height
            ),
            frameWidth: UInt32(display.image.width),
            frameHeight: UInt32(display.image.height)
        )
        let cropRect = CGRect(
            x: CGFloat(crop.x),
            y: CGFloat(crop.y),
            width: CGFloat(crop.width),
            height: CGFloat(crop.height)
        )
        guard let image = display.image.cropping(to: cropRect) else {
            throw BacklogImageError.cropFailed
        }

        let imagePath = try imagePathForLemma(
            imagesDir: imagesDirectoryURL.path,
            lemma: lemma
        )
        let imageURL = URL(fileURLWithPath: imagePath)
        try FileManager.default.createDirectory(
            at: imageURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        guard let destination = CGImageDestinationCreateWithURL(
            imageURL as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw BacklogImageError.pngDestinationUnavailable
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw BacklogImageError.pngWriteFailed
        }
        return imagePath
    }
}
