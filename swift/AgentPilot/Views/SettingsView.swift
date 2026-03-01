import SwiftUI

/// Settings view showing server status, auth token, and permission state.
struct SettingsView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Form {
            // MARK: Agent
            Section("Agent") {
                HStack {
                    Text("Status")
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(appState.agentClient.isConnected ? Color.green : Color.red)
                            .frame(width: 10, height: 10)
                        Text(appState.agentClient.isConnected ? "Connected" : "Disconnected")
                    }
                }

                HStack {
                    Text("Agent Port")
                    Spacer()
                    Text("\(appState.agentClient.agentPort)")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Text("Start the Python agent with: python -m agentpilot --serve")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // MARK: Server Status
            Section("Server") {
                HStack {
                    Text("Status")
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(appState.isServerRunning ? Color.green : Color.red)
                            .frame(width: 10, height: 10)
                        Text(appState.isServerRunning ? "Running" : "Stopped")
                            .foregroundStyle(appState.isServerRunning ? .green : .red)
                    }
                }

                HStack {
                    Text("Port")
                    Spacer()
                    Text("\(appState.serverPort)")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                if let error = appState.serverError {
                    HStack {
                        Text("Error")
                        Spacer()
                        Text(error)
                            .foregroundStyle(.red)
                            .font(.caption)
                    }
                }

                HStack {
                    if appState.isServerRunning {
                        Button("Stop Server") {
                            appState.stopServer()
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Button("Start Server") {
                            appState.startServer()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }

            // MARK: Authentication
            Section("Authentication") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("API Token")
                        .font(.headline)

                    HStack {
                        Text(appState.tokenManager.token)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Spacer()

                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(appState.tokenManager.token, forType: .string)
                        } label: {
                            Image(systemName: "doc.on.doc")
                        }
                        .buttonStyle(.bordered)
                        .help("Copy token to clipboard")
                    }

                    Text("Use as: Authorization: Bearer <token>")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // MARK: Permissions
            Section("Permissions") {
                HStack {
                    Text("Accessibility")
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(appState.permissionManager.isAccessibilityGranted ? Color.green : Color.red)
                            .frame(width: 10, height: 10)
                        Text(appState.permissionManager.isAccessibilityGranted ? "Granted" : "Not Granted")
                    }
                }

                if !appState.permissionManager.isAccessibilityGranted {
                    HStack {
                        Button("Request Permission") {
                            appState.permissionManager.requestAccessibility()
                        }
                        .buttonStyle(.borderedProminent)

                        Button("Open System Settings") {
                            appState.permissionManager.openAccessibilitySettings()
                        }
                        .buttonStyle(.bordered)
                    }
                }

                HStack {
                    Text("Screen Recording")
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(appState.permissionManager.isScreenRecordingGranted ? Color.green : Color.red)
                            .frame(width: 10, height: 10)
                        Text(appState.permissionManager.isScreenRecordingGranted ? "Granted" : "Not Granted")
                    }
                }

                if !appState.permissionManager.isScreenRecordingGranted {
                    HStack {
                        Button("Request Permission") {
                            appState.permissionManager.requestScreenRecording()
                        }
                        .buttonStyle(.borderedProminent)

                        Button("Open System Settings") {
                            appState.permissionManager.openScreenRecordingSettings()
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            // MARK: Kill Switch
            Section("Emergency Stop") {
                HStack {
                    Text("Kill Switch")
                    Spacer()
                    Text("Cmd + Shift + Escape")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Text("Press this key combination at any time to immediately stop the agent.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 450)
    }
}
