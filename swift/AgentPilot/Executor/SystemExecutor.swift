import Foundation
import AppKit

/// Provides system information queries.
enum SystemExecutor {

    struct SystemInfo: Encodable {
        let osVersion: String
        let hostname: String
        let memoryGB: Double
        let displays: [DisplayInfo]
        let uptime: Double

        enum CodingKeys: String, CodingKey {
            case osVersion = "os_version"
            case hostname
            case memoryGB = "memory_gb"
            case displays
            case uptime
        }
    }

    struct DisplayInfo: Encodable {
        let width: Int
        let height: Int
        let scaleFactor: Double

        enum CodingKeys: String, CodingKey {
            case width
            case height
            case scaleFactor = "scale_factor"
        }
    }

    /// Returns system information including OS version, memory, displays, and uptime.
    static func getSystemInfo() -> SystemInfo {
        let processInfo = ProcessInfo.processInfo

        let osVersion = processInfo.operatingSystemVersionString
        let hostname = processInfo.hostName
        let memoryGB = Double(processInfo.physicalMemory) / (1024.0 * 1024.0 * 1024.0)
        let uptime = processInfo.systemUptime

        let displays: [DisplayInfo] = NSScreen.screens.map { screen in
            let frame = screen.frame
            let backingScaleFactor = screen.backingScaleFactor
            return DisplayInfo(
                width: Int(frame.width),
                height: Int(frame.height),
                scaleFactor: Double(backingScaleFactor)
            )
        }

        return SystemInfo(
            osVersion: osVersion,
            hostname: hostname,
            memoryGB: round(memoryGB * 100) / 100,
            displays: displays,
            uptime: round(uptime * 100) / 100
        )
    }
}
