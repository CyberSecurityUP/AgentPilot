import Foundation
import AppKit
import ApplicationServices
import CoreGraphics

/// Provides functionality to query and manage window information via the Accessibility API.
enum WindowExecutor {

    struct ActiveWindowInfo {
        let appName: String
        let title: String
        let pid: Int32
    }

    struct WindowInfo: Encodable {
        let windowId: Int
        let appName: String
        let pid: Int32
        let title: String
        let position: Position?
        let size: Size?
        let isOnScreen: Bool

        struct Position: Encodable {
            let x: Double
            let y: Double
        }

        struct Size: Encodable {
            let width: Double
            let height: Double
        }

        enum CodingKeys: String, CodingKey {
            case windowId = "window_id"
            case appName = "app_name"
            case pid
            case title
            case position
            case size
            case isOnScreen = "is_on_screen"
        }
    }

    enum WindowError: LocalizedError {
        case actionFailed(String)
        case windowNotFound
        case invalidAction(String)

        var errorDescription: String? {
            switch self {
            case .actionFailed(let reason):
                return "Window action failed: \(reason)"
            case .windowNotFound:
                return "No window found for the given PID"
            case .invalidAction(let action):
                return "Invalid window action: \(action)"
            }
        }
    }

    /// Returns information about the currently active (frontmost) window.
    /// Uses NSWorkspace for the app name/PID and the AX API for the window title.
    static func getActiveWindow() -> ActiveWindowInfo? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else {
            return nil
        }

        let pid = frontApp.processIdentifier
        let appName = frontApp.localizedName ?? "Unknown"

        // Use Accessibility API to get the focused window title
        let appElement = AXUIElementCreateApplication(pid)
        var focusedWindow: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedWindow)

        var windowTitle = ""
        if result == .success, let window = focusedWindow {
            var titleValue: CFTypeRef?
            let titleResult = AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &titleValue)
            if titleResult == .success, let title = titleValue as? String {
                windowTitle = title
            }
        }

        return ActiveWindowInfo(appName: appName, title: windowTitle, pid: pid)
    }

    // MARK: - List Windows

    /// Lists all on-screen windows, optionally filtered by app name.
    static func listWindows(appName: String?) -> [WindowInfo] {
        guard let windowList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        var results: [WindowInfo] = []

        for info in windowList {
            // Filter to normal windows (layer 0)
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else {
                continue
            }

            let ownerName = info[kCGWindowOwnerName as String] as? String ?? "Unknown"

            // Optionally filter by app name
            if let filterName = appName, !filterName.isEmpty {
                guard ownerName.lowercased().contains(filterName.lowercased()) else {
                    continue
                }
            }

            let windowId = info[kCGWindowNumber as String] as? Int ?? 0
            let ownerPid = info[kCGWindowOwnerPID as String] as? Int32 ?? 0
            let title = info[kCGWindowName as String] as? String ?? ""
            let isOnScreen = (info[kCGWindowIsOnscreen as String] as? Bool) ?? true

            var position: WindowInfo.Position? = nil
            var size: WindowInfo.Size? = nil

            if let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
               let rect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) {
                position = WindowInfo.Position(x: Double(rect.origin.x), y: Double(rect.origin.y))
                size = WindowInfo.Size(width: Double(rect.size.width), height: Double(rect.size.height))
            }

            results.append(WindowInfo(
                windowId: windowId,
                appName: ownerName,
                pid: ownerPid,
                title: title,
                position: position,
                size: size,
                isOnScreen: isOnScreen
            ))
        }

        return results
    }

    // MARK: - Manage Window

    /// Performs a window management action on the focused window of the given PID.
    static func manageWindow(pid: pid_t, action: String, x: Double?, y: Double?, width: Double?, height: Double?) throws -> Bool {
        let appElement = AXUIElementCreateApplication(pid)

        // Get the focused window
        var windowRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &windowRef)
        guard result == .success, let window = windowRef else {
            throw WindowError.windowNotFound
        }

        let axWindow = window as! AXUIElement

        switch action.lowercased() {
        case "move":
            guard let x = x, let y = y else {
                throw WindowError.actionFailed("move requires x and y parameters")
            }
            var point = CGPoint(x: x, y: y)
            guard let positionValue = AXValueCreate(.cgPoint, &point) else {
                throw WindowError.actionFailed("Failed to create position value")
            }
            let setResult = AXUIElementSetAttributeValue(axWindow, kAXPositionAttribute as CFString, positionValue)
            guard setResult == .success else {
                throw WindowError.actionFailed("Failed to set window position")
            }
            return true

        case "resize":
            guard let width = width, let height = height else {
                throw WindowError.actionFailed("resize requires width and height parameters")
            }
            var size = CGSize(width: width, height: height)
            guard let sizeValue = AXValueCreate(.cgSize, &size) else {
                throw WindowError.actionFailed("Failed to create size value")
            }
            let setResult = AXUIElementSetAttributeValue(axWindow, kAXSizeAttribute as CFString, sizeValue)
            guard setResult == .success else {
                throw WindowError.actionFailed("Failed to set window size")
            }
            return true

        case "minimize":
            let minimizeResult = AXUIElementPerformAction(axWindow, "AXMinimize" as CFString)
            guard minimizeResult == .success else {
                throw WindowError.actionFailed("Failed to minimize window")
            }
            return true

        case "close":
            var closeButtonRef: CFTypeRef?
            let closeResult = AXUIElementCopyAttributeValue(axWindow, kAXCloseButtonAttribute as CFString, &closeButtonRef)
            guard closeResult == .success, let closeButton = closeButtonRef else {
                throw WindowError.actionFailed("Failed to find close button")
            }
            let pressResult = AXUIElementPerformAction(closeButton as! AXUIElement, kAXPressAction as CFString)
            guard pressResult == .success else {
                throw WindowError.actionFailed("Failed to press close button")
            }
            return true

        case "fullscreen":
            var fullscreenButtonRef: CFTypeRef?
            let fsResult = AXUIElementCopyAttributeValue(axWindow, kAXFullScreenButtonAttribute as CFString, &fullscreenButtonRef)
            guard fsResult == .success, let fullscreenButton = fullscreenButtonRef else {
                throw WindowError.actionFailed("Failed to find fullscreen button")
            }
            let pressResult = AXUIElementPerformAction(fullscreenButton as! AXUIElement, kAXPressAction as CFString)
            guard pressResult == .success else {
                throw WindowError.actionFailed("Failed to press fullscreen button")
            }
            return true

        case "raise":
            let raiseResult = AXUIElementPerformAction(axWindow, kAXRaiseAction as CFString)
            guard raiseResult == .success else {
                throw WindowError.actionFailed("Failed to raise window")
            }
            return true

        default:
            throw WindowError.invalidAction(action)
        }
    }
}
