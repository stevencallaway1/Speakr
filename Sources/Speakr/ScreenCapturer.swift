import Foundation
import AppKit
import ScreenCaptureKit
import os.log

/// One-shot screen capture of a rectangle via ScreenCaptureKit. There is no
/// continuous capture anywhere in Speakr: one image per explicit user action,
/// held in memory only.
enum ScreenCapturer {
    private static let log = Logger(subsystem: "com.speakr.app", category: "capture")

    /// Capture `rect` (AppKit screen coordinates, bottom-left origin, points)
    /// at native Retina resolution.
    static func capture(rect: CGRect) async throws -> CGImage {
        guard PermissionManager.screenRecordingGranted else {
            throw ReadError.screenRecordingDenied
        }
        do {
            return try await capturePermitted(rect: rect)
        } catch let error as NSError where error.domain == SCStreamErrorDomain
            && error.code == SCStreamError.Code.userDeclined.rawValue {
            throw ReadError.screenRecordingDenied
        }
    }

    private static func capturePermitted(rect: CGRect) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: true)

        // Convert AppKit rect to CG global coordinates (top-left origin).
        guard let primary = NSScreen.screens.first else { throw ReadError.captureFailed }
        let cgRect = CGRect(x: rect.origin.x,
                            y: primary.frame.maxY - rect.maxY,
                            width: rect.width, height: rect.height)

        // Find the display containing the rect's center.
        let center = CGPoint(x: cgRect.midX, y: cgRect.midY)
        guard let display = content.displays.first(where: { $0.frame.contains(center) })
                ?? content.displays.first else {
            throw ReadError.captureFailed
        }
        let local = CGRect(x: cgRect.origin.x - display.frame.origin.x,
                           y: cgRect.origin.y - display.frame.origin.y,
                           width: cgRect.width, height: cgRect.height)
            .intersection(CGRect(origin: .zero, size: display.frame.size))
        guard !local.isEmpty else { throw ReadError.captureFailed }

        let scale = NSScreen.screens
            .first { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID == display.displayID }?
            .backingScaleFactor ?? 2.0

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.sourceRect = local
        config.width = Int(local.width * scale)
        config.height = Int(local.height * scale)
        config.showsCursor = false
        config.captureResolution = .best

        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: config)
        return image
    }
}
