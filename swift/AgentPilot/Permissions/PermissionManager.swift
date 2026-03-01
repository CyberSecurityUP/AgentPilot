import Foundation
import Observation
import ApplicationServices
import AppKit
import CoreGraphics

/// Manages accessibility and screen recording permission state and provides
/// helpers to prompt or redirect the user to System Settings.
@Observable
final class PermissionManager {
    var isAccessibilityGranted: Bool = false
    var isScreenRecordingGranted: Bool = false

    private var timer: Timer?

    init() {
        checkAccessibility()
        checkScreenRecording()
        startPolling()
    }

    deinit {
        timer?.invalidate()
    }

    /// Checks the current accessibility trust status (without prompting).
    func checkAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false] as CFDictionary
        isAccessibilityGranted = AXIsProcessTrustedWithOptions(options)
    }

    /// Prompts the user for accessibility permission if not yet granted.
    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        isAccessibilityGranted = AXIsProcessTrustedWithOptions(options)
    }

    /// Opens System Settings to the Accessibility > Privacy pane.
    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Screen Recording

    /// Checks whether screen recording permission is granted by attempting a small capture.
    func checkScreenRecording() {
        if let image = CGWindowListCreateImage(
            CGRect(x: 0, y: 0, width: 1, height: 1),
            .optionOnScreenOnly,
            kCGNullWindowID,
            []
        ) {
            isScreenRecordingGranted = image.width > 0
        } else {
            isScreenRecordingGranted = false
        }
    }

    /// Requests screen recording permission from the system.
    func requestScreenRecording() {
        if #available(macOS 15, *) {
            CGRequestScreenCaptureAccess()
        } else {
            openScreenRecordingSettings()
        }
    }

    /// Opens System Settings to the Screen Recording privacy pane.
    func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Private

    private func startPolling() {
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            DispatchQueue.main.async {
                self?.checkAccessibility()
                self?.checkScreenRecording()
            }
        }
    }
}
