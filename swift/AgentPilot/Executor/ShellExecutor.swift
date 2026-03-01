import Foundation

/// Provides sandboxed shell command execution.
enum ShellExecutor {

    struct ShellResult: Encodable {
        let stdout: String
        let stderr: String
        let exitCode: Int32

        enum CodingKeys: String, CodingKey {
            case stdout
            case stderr
            case exitCode = "exit_code"
        }
    }

    enum ShellError: LocalizedError {
        case timeout
        case commandBlocked(String)
        case outputTooLarge

        var errorDescription: String? {
            switch self {
            case .timeout:
                return "Command timed out"
            case .commandBlocked(let command):
                return "Command blocked for safety: \(command)"
            case .outputTooLarge:
                return "Command output exceeded maximum allowed size"
            }
        }
    }

    static let blockedCommands = ["sudo", "rm -rf /", "mkfs", "dd if="]

    /// Runs a shell command via /bin/bash -c with timeout and output limits.
    static func run(command: String, timeoutSeconds: Double = 30, maxOutputBytes: Int = 1_000_000) throws -> ShellResult {
        // Check for blocked commands
        let lowered = command.lowercased().trimmingCharacters(in: .whitespaces)
        for blocked in blockedCommands {
            if lowered.hasPrefix(blocked) || lowered.contains(" " + blocked) || lowered == blocked {
                throw ShellError.commandBlocked(blocked)
            }
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", command]

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let group = DispatchGroup()
        var stdoutData = Data()
        var stderrData = Data()

        group.enter()
        stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                stdoutPipe.fileHandleForReading.readabilityHandler = nil
                group.leave()
            } else {
                stdoutData.append(data)
            }
        }

        group.enter()
        stderrPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                stderrPipe.fileHandleForReading.readabilityHandler = nil
                group.leave()
            } else {
                stderrData.append(data)
            }
        }

        try process.run()

        let timeoutResult = group.wait(timeout: .now() + timeoutSeconds)

        if timeoutResult == .timedOut {
            process.terminate()
            throw ShellError.timeout
        }

        process.waitUntilExit()

        if stdoutData.count > maxOutputBytes || stderrData.count > maxOutputBytes {
            throw ShellError.outputTooLarge
        }

        let stdoutString = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderrString = String(data: stderrData, encoding: .utf8) ?? ""

        return ShellResult(
            stdout: stdoutString,
            stderr: stderrString,
            exitCode: process.terminationStatus
        )
    }
}
