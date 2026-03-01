import Foundation
import AppKit

enum ShortcutExecutor {
    struct ShortcutResult {
        let output: String?
        let success: Bool
    }

    /// Runs a macOS Shortcut by name, optionally passing input text.
    /// Uses AppleScript to invoke the Shortcuts app.
    static func runShortcut(name: String, input: String? = nil) throws -> ShortcutResult {
        var script: String
        if let input = input {
            script = """
            tell application "Shortcuts Events"
                run shortcut "\(name)" with input "\(input)"
            end tell
            """
        } else {
            script = """
            tell application "Shortcuts Events"
                run shortcut "\(name)"
            end tell
            """
        }

        let appleScript = NSAppleScript(source: script)
        var errorInfo: NSDictionary?
        let result = appleScript?.executeAndReturnError(&errorInfo)

        if let errorInfo {
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "Unknown error"
            throw ExecutorError.appleScriptFailed(message)
        }

        return ShortcutResult(output: result?.stringValue, success: true)
    }
}
