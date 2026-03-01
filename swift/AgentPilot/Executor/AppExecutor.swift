import Foundation
import AppKit

/// Provides functionality to open and focus macOS applications.
enum AppExecutor {

    struct AppResult {
        let opened: Bool
        let pid: Int32?
    }

    /// Opens an application by name.
    /// First tries NSWorkspace, then falls back to AppleScript.
    static func openApp(name: String) throws -> AppResult {
        // Try NSWorkspace first
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifierGuess(for: name)) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true

            var resultPid: Int32?
            let semaphore = DispatchSemaphore(value: 0)
            var openError: Error?

            NSWorkspace.shared.openApplication(at: url, configuration: config) { app, error in
                resultPid = app?.processIdentifier
                openError = error
                semaphore.signal()
            }
            semaphore.wait()

            if openError == nil {
                return AppResult(opened: true, pid: resultPid)
            }
        }

        // Search by name in common application directories
        let appPaths = [
            "/Applications/\(name).app",
            "/Applications/Utilities/\(name).app",
            "/System/Applications/\(name).app",
            "/System/Applications/Utilities/\(name).app"
        ]

        for path in appPaths {
            let url = URL(fileURLWithPath: path)
            if FileManager.default.fileExists(atPath: path) {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true

                var resultPid: Int32?
                let semaphore = DispatchSemaphore(value: 0)
                var openError: Error?

                NSWorkspace.shared.openApplication(at: url, configuration: config) { app, error in
                    resultPid = app?.processIdentifier
                    openError = error
                    semaphore.signal()
                }
                semaphore.wait()

                if openError == nil {
                    return AppResult(opened: true, pid: resultPid)
                }
            }
        }

        // Fallback: AppleScript
        let script = NSAppleScript(source: """
            tell application "\(name)" to activate
        """)
        var errorInfo: NSDictionary?
        script?.executeAndReturnError(&errorInfo)

        if let errorInfo {
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "Unknown AppleScript error"
            throw ExecutorError.appleScriptFailed(message)
        }

        // Find the PID after activation via AppleScript
        let pid = NSWorkspace.shared.runningApplications
            .first(where: { $0.localizedName == name })?.processIdentifier

        return AppResult(opened: true, pid: pid)
    }

    /// Focuses (activates) an already-running application by name.
    static func focusApp(name: String) throws -> Bool {
        // Try finding the running app first
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == name }) {
            return app.activate()
        }

        // Fallback: AppleScript
        let script = NSAppleScript(source: """
            tell application "\(name)" to activate
        """)
        var errorInfo: NSDictionary?
        script?.executeAndReturnError(&errorInfo)

        if let errorInfo {
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "Unknown AppleScript error"
            throw ExecutorError.appleScriptFailed(message)
        }
        return true
    }

    // MARK: - List Running Apps

    struct RunningApp: Encodable {
        let name: String
        let pid: Int32
        let isActive: Bool
        let bundleIdentifier: String?

        enum CodingKeys: String, CodingKey {
            case name
            case pid
            case isActive = "is_active"
            case bundleIdentifier = "bundle_identifier"
        }
    }

    /// Lists all running GUI applications (activation policy .regular).
    static func listRunningApps() -> [RunningApp] {
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .map { app in
                RunningApp(
                    name: app.localizedName ?? "Unknown",
                    pid: app.processIdentifier,
                    isActive: app.isActive,
                    bundleIdentifier: app.bundleIdentifier
                )
            }
    }

    // MARK: - Helpers

    /// Best-effort mapping from display name to bundle identifier.
    private static func bundleIdentifierGuess(for name: String) -> String {
        let known: [String: String] = [
            "Safari": "com.apple.Safari",
            "Finder": "com.apple.finder",
            "Terminal": "com.apple.Terminal",
            "Notes": "com.apple.Notes",
            "TextEdit": "com.apple.TextEdit",
            "Calculator": "com.apple.calculator",
            "Calendar": "com.apple.iCal",
            "Mail": "com.apple.mail",
            "Maps": "com.apple.Maps",
            "Music": "com.apple.Music",
            "Photos": "com.apple.Photos",
            "Preview": "com.apple.Preview",
            "Reminders": "com.apple.reminders",
            "System Settings": "com.apple.systempreferences",
            "System Preferences": "com.apple.systempreferences",
            "Xcode": "com.apple.dt.Xcode",
            "Activity Monitor": "com.apple.ActivityMonitor",
        ]
        return known[name] ?? "com.apple.\(name)"
    }
}

enum ExecutorError: LocalizedError {
    case appleScriptFailed(String)
    case windowQueryFailed(String)

    var errorDescription: String? {
        switch self {
        case .appleScriptFailed(let message):
            return "AppleScript error: \(message)"
        case .windowQueryFailed(let message):
            return "Window query error: \(message)"
        }
    }
}
