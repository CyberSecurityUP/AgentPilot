import Foundation
import AppKit
import CoreGraphics

enum ScreenshotError: Error, LocalizedError {
    case captureFailure
    case encodingFailure
    case windowNotFound

    var errorDescription: String? {
        switch self {
        case .captureFailure: return "Failed to capture screenshot"
        case .encodingFailure: return "Failed to encode screenshot to PNG"
        case .windowNotFound: return "Window not found for screenshot"
        }
    }
}

/// Captures screenshots using CoreGraphics.
enum ScreenshotExecutor {
    /// Captures the entire screen and returns base64-encoded PNG data.
    static func captureScreen() throws -> (base64: String, width: Int, height: Int) {
        guard let cgImage = CGWindowListCreateImage(
            CGRect.null,
            .optionOnScreenOnly,
            kCGNullWindowID,
            [.bestResolution]
        ) else {
            throw ScreenshotError.captureFailure
        }

        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            throw ScreenshotError.encodingFailure
        }

        return (
            base64: pngData.base64EncodedString(),
            width: cgImage.width,
            height: cgImage.height
        )
    }

    /// Captures a specific window by PID and returns base64-encoded PNG.
    static func captureWindow(pid: pid_t) throws -> (base64: String, width: Int, height: Int) {
        // Get window list for the process
        let windowList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] ?? []

        guard let windowInfo = windowList.first(where: {
            ($0[kCGWindowOwnerPID as String] as? pid_t) == pid
        }),
        let windowID = windowInfo[kCGWindowNumber as String] as? CGWindowID else {
            throw ScreenshotError.windowNotFound
        }

        // Get window bounds
        guard let boundsDict = windowInfo[kCGWindowBounds as String] as? [String: Any],
              let rect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
            throw ScreenshotError.windowNotFound
        }

        guard let cgImage = CGWindowListCreateImage(
            rect,
            .optionIncludingWindow,
            windowID,
            [.bestResolution]
        ) else {
            throw ScreenshotError.captureFailure
        }

        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            throw ScreenshotError.encodingFailure
        }

        return (
            base64: pngData.base64EncodedString(),
            width: cgImage.width,
            height: cgImage.height
        )
    }
}
