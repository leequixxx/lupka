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
            L10n.text("The captured frame for the selected word is no longer available.")
        case .cropFailed:
            L10n.text("Lupka could not crop the selected word from the captured frame.")
        case .pngDestinationUnavailable:
            L10n.text("Lupka could not prepare the backlog image for writing.")
        case .pngWriteFailed:
            L10n.text("Lupka could not write the backlog image.")
        }
    }
}

struct BacklogImageFileError: Error {
    let path: String
    let underlying: NSError
}

@MainActor
struct MarkdownBacklog {
    let backlogURL: URL
    let imagesDirectoryURL: URL
    let timestamp: () -> String
    private let addEntry: (String, LookupEntry) throws -> AddOutcome

    init(
        backlogURL: URL,
        imagesDirectoryURL: URL,
        timestamp: @escaping () -> String = {
            ISO8601DateFormatter().string(from: Date())
        },
        addEntry: @escaping (String, LookupEntry) throws -> AddOutcome = { path, entry in
            try markdownSinkAdd(path: path, entry: entry)
        }
    ) {
        self.backlogURL = backlogURL
        self.imagesDirectoryURL = imagesDirectoryURL
        self.timestamp = timestamp
        self.addEntry = addEntry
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
            sourceApp: capture.sourceApp,
            imagePath: imagePath,
            timestamp: timestamp()
        )
        do {
            switch try addEntry(backlogURL.path, entry) {
            case .added:
                return .saved
            case .duplicate:
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: imagePath))
                return .alreadySaved
            }
        } catch {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: imagePath))
            throw error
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
        let directory = imageURL.deletingLastPathComponent()
        let temporaryURL = directory.appendingPathComponent(
            ".\(imageURL.lastPathComponent).\(UUID().uuidString).tmp"
        )
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            guard let destination = CGImageDestinationCreateWithURL(
                temporaryURL as CFURL,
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
            try FileManager.default.moveItem(at: temporaryURL, to: imageURL)
            return imagePath
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
            if error is BacklogImageError { throw error }
            let underlying = error as NSError
            let path = underlying.userInfo[NSFilePathErrorKey] as? String ?? imagePath
            throw BacklogImageFileError(path: path, underlying: underlying)
        }
    }
}
