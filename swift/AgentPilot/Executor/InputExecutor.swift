import Foundation
import CoreGraphics

/// Provides keyboard input simulation via CGEvents.
enum InputExecutor {

    enum InputError: LocalizedError {
        case eventCreationFailed
        case textTooLong(Int)

        var errorDescription: String? {
            switch self {
            case .eventCreationFailed:
                return "Failed to create CGEvent for key press"
            case .textTooLong(let length):
                return "Text length \(length) exceeds maximum of 500 characters"
            }
        }
    }

    enum KeyError: LocalizedError {
        case unknownKey(String)

        var errorDescription: String? {
            switch self {
            case .unknownKey(let name):
                return "Unknown key: \(name)"
            }
        }
    }

    // MARK: - Key Maps

    /// Maps named keys to CGKeyCode values (US-QWERTY layout).
    static let keyNameMap: [String: CGKeyCode] = [
        "return": 0x24, "enter": 0x24,
        "tab": 0x30,
        "space": 0x31,
        "delete": 0x33, "backspace": 0x33,
        "escape": 0x35, "esc": 0x35,
        "forwarddelete": 0x75,
        "left": 0x7B, "right": 0x7C, "down": 0x7D, "up": 0x7E,
        "home": 0x73, "end": 0x77, "pageup": 0x74, "pagedown": 0x79,
        "f1": 0x7A, "f2": 0x78, "f3": 0x63, "f4": 0x76,
        "f5": 0x60, "f6": 0x61, "f7": 0x62, "f8": 0x64,
        "f9": 0x65, "f10": 0x6D, "f11": 0x67, "f12": 0x6F,
    ]

    /// Maps single characters to CGKeyCode values (US-QWERTY layout).
    static let charKeyMap: [Character: CGKeyCode] = [
        "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03, "h": 0x04,
        "g": 0x05, "z": 0x06, "x": 0x07, "c": 0x08, "v": 0x09,
        "b": 0x0B, "q": 0x0C, "w": 0x0D, "e": 0x0E, "r": 0x0F,
        "y": 0x10, "t": 0x11,
        "1": 0x12, "2": 0x13, "3": 0x14, "4": 0x15, "5": 0x17,
        "6": 0x16, "7": 0x1A, "8": 0x1C, "9": 0x19, "0": 0x1D,
        "o": 0x1F, "u": 0x20, "i": 0x22, "p": 0x23,
        "l": 0x25, "j": 0x26, "k": 0x28,
        "n": 0x2D, "m": 0x2E,
    ]

    // MARK: - Modifier Parsing

    /// Converts modifier name strings to CGEventFlags.
    static func parseModifierFlags(_ modifiers: [String]) -> CGEventFlags {
        var flags = CGEventFlags()
        for mod in modifiers {
            switch mod.lowercased() {
            case "command", "cmd":
                flags.insert(.maskCommand)
            case "shift":
                flags.insert(.maskShift)
            case "control", "ctrl":
                flags.insert(.maskControl)
            case "option", "alt":
                flags.insert(.maskAlternate)
            default:
                break
            }
        }
        return flags
    }

    // MARK: - Named Key Press

    /// Presses a named key (e.g. "return", "tab", "f1") with optional modifiers.
    static func pressNamedKey(_ name: String, modifiers: [String] = []) throws {
        let lowered = name.lowercased()
        guard let keyCode = keyNameMap[lowered] else {
            throw KeyError.unknownKey(name)
        }
        let flags = parseModifierFlags(modifiers)
        try pressKey(keyCode: keyCode, flags: flags)
    }

    // MARK: - Hotkey Combo

    /// Presses a hotkey combo like "command+c" or "ctrl+shift+a".
    /// The last component is the key, all preceding components are modifiers.
    static func pressHotkey(_ combo: String) throws {
        let parts = combo.split(separator: "+").map { String($0).trimmingCharacters(in: .whitespaces) }
        guard !parts.isEmpty else {
            throw KeyError.unknownKey(combo)
        }

        let keyPart = parts.last!.lowercased()
        let modifierParts = parts.dropLast().map { $0 }
        let flags = parseModifierFlags(modifierParts)

        // Try named key first
        if let keyCode = keyNameMap[keyPart] {
            try pressKey(keyCode: keyCode, flags: flags)
            return
        }

        // Try single character
        if keyPart.count == 1, let char = keyPart.first, let keyCode = charKeyMap[char] {
            try pressKey(keyCode: keyCode, flags: flags)
            return
        }

        throw KeyError.unknownKey(keyPart)
    }

    /// Types the given text using CGEvents, with optional delay between keystrokes.
    /// Uses the unicode string approach for reliable arbitrary character input.
    static func typeText(_ text: String, delayMs: Int = 50) throws {
        let source = CGEventSource(stateID: .hidSystemState)

        for character in text {
            guard let first = character.utf16.first else { continue }

            guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                  let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else {
                throw InputError.eventCreationFailed
            }

            var unichar = first
            keyDown.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unichar)
            keyUp.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unichar)

            keyDown.post(tap: .cghidEventTap)
            keyUp.post(tap: .cghidEventTap)

            if delayMs > 0 {
                Thread.sleep(forTimeInterval: Double(delayMs) / 1000.0)
            }
        }
    }

    /// Presses a single key with optional modifiers.
    static func pressKey(keyCode: CGKeyCode, flags: CGEventFlags = []) throws {
        let source = CGEventSource(stateID: .hidSystemState)

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            throw InputError.eventCreationFailed
        }

        keyDown.flags = flags
        keyUp.flags = flags

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}
