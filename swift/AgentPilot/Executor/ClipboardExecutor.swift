import Foundation
import AppKit

/// Provides read/write access to the macOS system clipboard.
enum ClipboardExecutor {

    /// Reads the current plain-text content from the system clipboard.
    static func read() -> String? {
        NSPasteboard.general.string(forType: .string)
    }

    /// Sets the system clipboard to the given plain-text string.
    static func set(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
