import Foundation
import AppKit

/// Provides functionality to list and manage running processes.
enum ProcessExecutor {

    struct ProcessInfo: Encodable {
        let pid: Int32
        let name: String
        let isActive: Bool
        let bundleIdentifier: String?

        enum CodingKeys: String, CodingKey {
            case pid
            case name
            case isActive = "is_active"
            case bundleIdentifier = "bundle_identifier"
        }
    }

    /// Lists running GUI applications (activation policy .regular).
    static func listProcesses() -> [ProcessInfo] {
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .map { app in
                ProcessInfo(
                    pid: app.processIdentifier,
                    name: app.localizedName ?? "Unknown",
                    isActive: app.isActive,
                    bundleIdentifier: app.bundleIdentifier
                )
            }
    }

    /// Terminates a process by PID. If force is true, uses forceTerminate().
    static func killProcess(pid: pid_t, force: Bool) -> Bool {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.processIdentifier == pid }) else {
            return false
        }

        if force {
            return app.forceTerminate()
        } else {
            return app.terminate()
        }
    }
}
