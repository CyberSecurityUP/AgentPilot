import Foundation
import AppKit
import Carbon.HIToolbox

/// Registers a global hotkey (Cmd+Shift+Escape) for emergency stop.
final class GlobalHotkey {
    private var monitor: Any?
    var onTrigger: (() -> Void)?

    func register() {
        // Use global monitor to catch the event when app is not focused
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Check for Cmd+Shift+Escape
            if event.modifierFlags.contains([.command, .shift]) && event.keyCode == UInt16(kVK_Escape) {
                DispatchQueue.main.async {
                    self?.onTrigger?()
                }
            }
        }
    }

    func unregister() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    deinit {
        unregister()
    }
}
