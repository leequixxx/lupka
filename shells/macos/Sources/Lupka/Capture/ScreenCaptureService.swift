import CoreGraphics
import ScreenCaptureKit

enum ScreenCaptureError: LocalizedError {
    case permissionDenied
    case displayNotFound

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            L10n.text("Lupka needs Screen Recording access to capture the screen.")
        case .displayNotFound:
            L10n.text("Lupka could not find a display that was available when capture started.")
        }
    }
}

@MainActor
final class ScreenCapturePermission {
    let preflight: () -> Bool
    private var captureWasDenied = false

    init(preflight: @escaping () -> Bool = { CGPreflightScreenCaptureAccess() }) {
        self.preflight = preflight
    }

    func hasAccess() -> Bool {
        guard preflight() else {
            // Once preflight sees the denial, a later positive result can indicate a new grant.
            captureWasDenied = false
            return false
        }
        return !captureWasDenied
    }

    func recordCaptureDenied() {
        captureWasDenied = true
    }

    func recordCaptureSucceeded() {
        captureWasDenied = false
    }
}

@MainActor
protocol ScreenCapturing {
    func capture() async throws -> [CapturedDisplayFrame]
}

@MainActor
final class ScreenCaptureService: ScreenCapturing {
    private let configuration: CaptureConfiguration
    private let permission: ScreenCapturePermission

    init(
        configuration: CaptureConfiguration = .default,
        permission: ScreenCapturePermission = ScreenCapturePermission()
    ) {
        self.configuration = configuration
        self.permission = permission
    }

    func capture() async throws -> [CapturedDisplayFrame] {
        guard permission.preflight() else {
            throw ScreenCaptureError.permissionDenied
        }
        do {
            let displays = try await captureDisplays()
            if !displays.isEmpty {
                permission.recordCaptureSucceeded()
            }
            return displays
        } catch {
            let captureError = Self.mapCaptureError(error)
            if case ScreenCaptureError.permissionDenied = captureError {
                permission.recordCaptureDenied()
            }
            throw captureError
        }
    }

    static func mapCaptureError(_ error: Error) -> Error {
        if let streamError = error as? SCStreamError, streamError.code == .userDeclined {
            return ScreenCaptureError.permissionDenied
        }
        return error
    }

    private func captureDisplays() async throws -> [CapturedDisplayFrame] {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: true
        )
        let geometry = content.displays.map {
            DisplayGeometry(displayID: $0.displayID, displayFrame: $0.frame)
        }
        let selectedGeometry = configuration.selectDisplays(geometry)
        let displaysByID = Dictionary(
            uniqueKeysWithValues: content.displays.map { ($0.displayID, $0) }
        )
        var capturedDisplays: [CapturedDisplayFrame] = []
        capturedDisplays.reserveCapacity(selectedGeometry.count)

        for displayGeometry in selectedGeometry {
            guard let display = displaysByID[displayGeometry.displayID] else {
                throw ScreenCaptureError.displayNotFound
            }
            let image = try await captureImage(
                display: display,
                sourceRect: CGRect(origin: .zero, size: display.frame.size)
            )
            capturedDisplays.append(
                CapturedDisplayFrame(
                    image: image,
                    displayID: displayGeometry.displayID,
                    displayFrame: displayGeometry.displayFrame
                )
            )
        }

        return capturedDisplays
    }

    private func captureImage(display: SCDisplay, sourceRect: CGRect) async throws -> CGImage {
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let scale = CGFloat(filter.pointPixelScale)
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = sourceRect
        configuration.width = max(1, Int((sourceRect.width * scale).rounded()))
        configuration.height = max(1, Int((sourceRect.height * scale).rounded()))
        configuration.showsCursor = false
        configuration.captureResolution = .best

        return try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: configuration
        )
    }
}
