import Foundation
import Observation

/// Central application state that holds all shared managers and the server instance.
@Observable
final class AppState {
    let tokenManager = TokenManager()
    let actionLogger = ActionLogger()
    let permissionManager = PermissionManager()
    let agentClient = AgentClient()
    let globalHotkey = GlobalHotkey()
    let persistentLogStore = PersistentLogStore()

    var server: AgentHTTPServer?
    var isServerRunning = false
    var serverError: String?
    var serverPort: UInt16 = 8420

    init() {
        actionLogger.persistentStore = persistentLogStore
    }

    /// Starts the HTTP server on the configured port.
    func startServer() {
        guard !isServerRunning else { return }

        let httpServer = AgentHTTPServer(
            tokenManager: tokenManager,
            actionLogger: actionLogger,
            permissionManager: permissionManager,
            persistentLogStore: persistentLogStore
        )

        do {
            try httpServer.start(port: serverPort)
            server = httpServer
            isServerRunning = true
            serverError = nil
            print("[AgentPilot] Server started on port \(serverPort)")
        } catch {
            serverError = error.localizedDescription
            isServerRunning = false
            print("[AgentPilot] Failed to start server: \(error.localizedDescription)")
        }
    }

    /// Stops the HTTP server.
    func stopServer() {
        server?.stop()
        server = nil
        isServerRunning = false
        print("[AgentPilot] Server stopped")
    }

    /// Sets up the global kill switch hotkey (Cmd+Shift+Escape).
    func setupGlobalHotkey() {
        globalHotkey.onTrigger = { [weak self] in
            guard let self else { return }
            print("[AgentPilot] KILL SWITCH ACTIVATED")
            Task {
                await self.agentClient.stopAgent()
            }
        }
        globalHotkey.register()
    }
}
