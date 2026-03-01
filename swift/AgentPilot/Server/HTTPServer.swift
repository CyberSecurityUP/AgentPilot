import Foundation
import AppKit
import Swifter

/// The main HTTP server that exposes tool endpoints for agent interaction.
final class AgentHTTPServer {
    private let server = HttpServer()
    private let tokenManager: TokenManager
    private let actionLogger: ActionLogger
    private let permissionManager: PermissionManager
    private let persistentLogStore: PersistentLogStore

    init(tokenManager: TokenManager, actionLogger: ActionLogger, permissionManager: PermissionManager, persistentLogStore: PersistentLogStore) {
        self.tokenManager = tokenManager
        self.actionLogger = actionLogger
        self.permissionManager = permissionManager
        self.persistentLogStore = persistentLogStore
        setupRoutes()
    }

    /// Starts the HTTP server on the given port.
    func start(port: UInt16 = 8420) throws {
        try server.start(in_port_t(port), forceIPv4: false, priority: .default)
    }

    /// Stops the HTTP server.
    func stop() {
        server.stop()
    }

    // MARK: - Route Setup

    private func setupRoutes() {
        // GET /health — no auth required
        server["/health"] = { [weak self] _ in
            guard let self else { return .internalServerError }

            let isAccessible = self.permissionManager.isAccessibilityGranted
            let isScreenRecording = self.permissionManager.isScreenRecordingGranted
            let health = HealthResponse(
                permissions: HealthResponse.Permissions(accessibility: isAccessible, screenRecording: isScreenRecording),
                version: "0.1.0"
            )
            let response = ToolResponse.ok(health)
            return self.jsonResponse(response)
        }

        // POST /tools/open_app
        server["/tools/open_app"] = { [weak self] request in
            guard let self else { return .internalServerError }

            // Auth check
            if let authError = self.checkAuth(request) {
                return authError
            }

            // Parse body
            guard let body = self.parseJSONBody(request),
                  let appName = body["app_name"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'app_name' in request body")
                self.actionLogger.log(tool: "open_app", params: "invalid", result: "Missing app_name", success: false)
                return self.jsonResponse(resp)
            }

            do {
                let result = try AppExecutor.openApp(name: appName)
                let data: JSONValue = .object([
                    "opened": .bool(result.opened),
                    "pid": result.pid != nil ? .int(Int(result.pid!)) : .null,
                    "app_name": .string(appName)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "open_app", params: appName, result: "Opened (pid: \(result.pid ?? -1))", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "OPEN_APP_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "open_app", params: appName, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // POST /tools/focus_app
        server["/tools/focus_app"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let appName = body["app_name"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'app_name' in request body")
                self.actionLogger.log(tool: "focus_app", params: "invalid", result: "Missing app_name", success: false)
                return self.jsonResponse(resp)
            }

            do {
                let focused = try AppExecutor.focusApp(name: appName)
                let data: JSONValue = .object([
                    "focused": .bool(focused),
                    "app_name": .string(appName)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "focus_app", params: appName, result: "Focused: \(focused)", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "FOCUS_APP_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "focus_app", params: appName, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // GET /tools/active_window
        server["/tools/active_window"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            if let info = WindowExecutor.getActiveWindow() {
                let data: JSONValue = .object([
                    "app_name": .string(info.appName),
                    "title": .string(info.title),
                    "pid": .int(Int(info.pid))
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "active_window", params: "", result: "\(info.appName): \(info.title)", success: true)
                return self.jsonResponse(resp)
            } else {
                let resp = ToolResponse<JSONValue>.error(code: "NO_ACTIVE_WINDOW", message: "No active window found")
                self.actionLogger.log(tool: "active_window", params: "", result: "No active window", success: false)
                return self.jsonResponse(resp)
            }
        }

        // MARK: - Phase 5A Tools

        // POST /tools/key_press
        server["/tools/key_press"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let key = body["key"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'key' in request body")
                self.actionLogger.log(tool: "key_press", params: "invalid", result: "Missing key", success: false)
                return self.jsonResponse(resp)
            }

            let modifiers = (body["modifiers"] as? [String]) ?? []

            do {
                try InputExecutor.pressNamedKey(key, modifiers: modifiers)
                let data: JSONValue = .object([
                    "pressed": .bool(true),
                    "key": .string(key),
                    "modifiers": .array(modifiers.map { .string($0) })
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "key_press", params: key, result: "Pressed", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "KEY_PRESS_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "key_press", params: key, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // POST /tools/hotkey
        server["/tools/hotkey"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let combo = body["combo"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'combo' in request body")
                self.actionLogger.log(tool: "hotkey", params: "invalid", result: "Missing combo", success: false)
                return self.jsonResponse(resp)
            }

            do {
                try InputExecutor.pressHotkey(combo)
                let data: JSONValue = .object([
                    "pressed": .bool(true),
                    "combo": .string(combo)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "hotkey", params: combo, result: "Pressed", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "HOTKEY_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "hotkey", params: combo, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // POST /tools/scroll
        server["/tools/scroll"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request) else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing or invalid JSON body")
                self.actionLogger.log(tool: "scroll", params: "invalid", result: "Missing body", success: false)
                return self.jsonResponse(resp)
            }

            let deltaX = Int32((body["delta_x"] as? Int) ?? 0)
            let deltaY = Int32((body["delta_y"] as? Int) ?? 0)
            let x = body["x"] as? Double
            let y = body["y"] as? Double

            do {
                try AccessibilityExecutor.scroll(deltaX: deltaX, deltaY: deltaY, x: x, y: y)
                let data: JSONValue = .object([
                    "scrolled": .bool(true),
                    "delta_x": .int(Int(deltaX)),
                    "delta_y": .int(Int(deltaY))
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "scroll", params: "dx:\(deltaX) dy:\(deltaY)", result: "Scrolled", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "SCROLL_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "scroll", params: "dx:\(deltaX) dy:\(deltaY)", result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // POST /tools/mouse_move
        server["/tools/mouse_move"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let x = body["x"] as? Double,
                  let y = body["y"] as? Double else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'x' and 'y' in request body")
                self.actionLogger.log(tool: "mouse_move", params: "invalid", result: "Missing x/y", success: false)
                return self.jsonResponse(resp)
            }

            do {
                try AccessibilityExecutor.mouseMove(x: x, y: y)
                let data: JSONValue = .object([
                    "moved": .bool(true),
                    "x": .double(x),
                    "y": .double(y)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "mouse_move", params: "(\(x), \(y))", result: "Moved", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "MOUSE_MOVE_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "mouse_move", params: "(\(x), \(y))", result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // POST /tools/drag
        server["/tools/drag"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let fromX = body["from_x"] as? Double,
                  let fromY = body["from_y"] as? Double,
                  let toX = body["to_x"] as? Double,
                  let toY = body["to_y"] as? Double else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing from_x, from_y, to_x, to_y in request body")
                self.actionLogger.log(tool: "drag", params: "invalid", result: "Missing coordinates", success: false)
                return self.jsonResponse(resp)
            }

            let duration = (body["duration"] as? Double) ?? 0.5

            do {
                try AccessibilityExecutor.drag(fromX: fromX, fromY: fromY, toX: toX, toY: toY, duration: duration)
                let data: JSONValue = .object([
                    "dragged": .bool(true),
                    "from": .object(["x": .double(fromX), "y": .double(fromY)]),
                    "to": .object(["x": .double(toX), "y": .double(toY)]),
                    "duration": .double(duration)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "drag", params: "(\(fromX),\(fromY))->(\(toX),\(toY))", result: "Dragged", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "DRAG_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "drag", params: "(\(fromX),\(fromY))->(\(toX),\(toY))", result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // MARK: - Phase 2 Tools

        // GET /tools/ui_elements
        server["/tools/ui_elements"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            // Parse query params — Swifter provides request.queryParams as [(String, String)]
            let queryDict = Dictionary(request.queryParams, uniquingKeysWith: { _, last in last })

            let maxDepth = queryDict["max_depth"].flatMap(Int.init) ?? 3
            let maxElements = queryDict["max_elements"].flatMap(Int.init) ?? 200

            // Determine PID: from app_name query param, or frontmost app
            let pid: pid_t
            let resolvedAppName: String

            if let appName = queryDict["app_name"], !appName.isEmpty {
                if let runningApp = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == appName }) {
                    pid = runningApp.processIdentifier
                    resolvedAppName = appName
                } else {
                    let resp = ToolResponse<JSONValue>.error(code: "APP_NOT_FOUND", message: "No running app found with name '\(appName)'")
                    self.actionLogger.log(tool: "ui_elements", params: appName, result: "App not found", success: false)
                    return self.jsonResponse(resp)
                }
            } else if let frontApp = NSWorkspace.shared.frontmostApplication {
                pid = frontApp.processIdentifier
                resolvedAppName = frontApp.localizedName ?? "Unknown"
            } else {
                let resp = ToolResponse<JSONValue>.error(code: "NO_ACTIVE_APP", message: "No frontmost application found")
                self.actionLogger.log(tool: "ui_elements", params: "", result: "No active app", success: false)
                return self.jsonResponse(resp)
            }

            let elements = AccessibilityExecutor.listElements(pid: pid, maxDepth: maxDepth, maxElements: maxElements)
            let resp = ToolResponse.ok(elements)
            self.actionLogger.log(tool: "ui_elements", params: resolvedAppName, result: "\(elements.count) elements", success: true)
            return self.jsonResponse(resp)
        }

        // POST /tools/click
        server["/tools/click"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request) else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing or invalid JSON body")
                self.actionLogger.log(tool: "click", params: "invalid", result: "Missing body", success: false)
                return self.jsonResponse(resp)
            }

            let clickType = (body["click_type"] as? String) ?? "left"

            // Determine click mode: element_id or position
            if let elementId = body["element_id"] as? String {
                do {
                    let clicked: Bool
                    if clickType.lowercased() == "left" {
                        clicked = try AccessibilityExecutor.click(elementId: elementId)
                    } else {
                        clicked = try AccessibilityExecutor.clickElement(elementId: elementId, clickType: clickType)
                    }
                    let data: JSONValue = .object([
                        "clicked": .bool(clicked),
                        "element_id": .string(elementId),
                        "click_type": .string(clickType)
                    ])
                    let resp = ToolResponse.ok(data)
                    self.actionLogger.log(tool: "click", params: "\(elementId) (\(clickType))", result: "Clicked", success: true)
                    return self.jsonResponse(resp)
                } catch {
                    let resp = ToolResponse<JSONValue>.error(code: "CLICK_FAILED", message: error.localizedDescription)
                    self.actionLogger.log(tool: "click", params: "\(elementId) (\(clickType))", result: error.localizedDescription, success: false)
                    return self.jsonResponse(resp)
                }
            } else if let posDict = body["position"] as? [String: Any],
                      let x = posDict["x"] as? Double,
                      let y = posDict["y"] as? Double {
                do {
                    let clicked = try AccessibilityExecutor.clickAtPosition(x: x, y: y, clickType: clickType)
                    let data: JSONValue = .object([
                        "clicked": .bool(clicked),
                        "position": .object(["x": .double(x), "y": .double(y)]),
                        "click_type": .string(clickType)
                    ])
                    let resp = ToolResponse.ok(data)
                    self.actionLogger.log(tool: "click", params: "(\(x), \(y)) \(clickType)", result: "Clicked at position", success: true)
                    return self.jsonResponse(resp)
                } catch {
                    let resp = ToolResponse<JSONValue>.error(code: "CLICK_FAILED", message: error.localizedDescription)
                    self.actionLogger.log(tool: "click", params: "(\(x), \(y)) \(clickType)", result: error.localizedDescription, success: false)
                    return self.jsonResponse(resp)
                }
            } else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Provide 'element_id' or 'position' {x, y}")
                self.actionLogger.log(tool: "click", params: "invalid", result: "Missing element_id or position", success: false)
                return self.jsonResponse(resp)
            }
        }

        // POST /tools/type_text
        server["/tools/type_text"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let text = body["text"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'text' in request body")
                self.actionLogger.log(tool: "type_text", params: "invalid", result: "Missing text", success: false)
                return self.jsonResponse(resp)
            }

            // Safety limit
            guard text.count <= 500 else {
                let resp = ToolResponse<JSONValue>.error(code: "TEXT_TOO_LONG", message: "Text length \(text.count) exceeds maximum of 500 characters")
                self.actionLogger.log(tool: "type_text", params: "(\(text.count) chars)", result: "Text too long", success: false)
                return self.jsonResponse(resp)
            }

            let delayMs = (body["delay_ms"] as? Int) ?? 50

            do {
                try InputExecutor.typeText(text, delayMs: delayMs)
                let data: JSONValue = .object([
                    "typed": .bool(true),
                    "length": .int(text.count)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "type_text", params: "(\(text.count) chars)", result: "Typed", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "TYPE_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "type_text", params: "(\(text.count) chars)", result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // GET /tools/clipboard — read clipboard contents
        // POST /tools/clipboard — set clipboard contents
        server["/tools/clipboard"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            if request.method == "POST" {
                guard let body = self.parseJSONBody(request),
                      let text = body["text"] as? String else {
                    let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'text' in request body")
                    self.actionLogger.log(tool: "clipboard_set", params: "invalid", result: "Missing text", success: false)
                    return self.jsonResponse(resp)
                }

                ClipboardExecutor.set(text)
                let data: JSONValue = .object([
                    "set": .bool(true),
                    "length": .int(text.count)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "clipboard_set", params: "(\(text.count) chars)", result: "Set", success: true)
                return self.jsonResponse(resp)
            } else {
                // GET (or any other method) — read clipboard
                let content = ClipboardExecutor.read()
                let data: JSONValue = .object([
                    "text": content != nil ? .string(content!) : .null
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "clipboard_read", params: "", result: "\(content?.count ?? 0) chars", success: true)
                return self.jsonResponse(resp)
            }
        }

        // MARK: - Phase 3 Tools

        // POST /tools/run_shortcut
        server["/tools/run_shortcut"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let name = body["name"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'name' in request body")
                self.actionLogger.log(tool: "run_shortcut", params: "invalid", result: "Missing name", success: false)
                return self.jsonResponse(resp)
            }

            let input = body["input"] as? String

            do {
                let result = try ShortcutExecutor.runShortcut(name: name, input: input)
                let data: JSONValue = .object([
                    "success": .bool(result.success),
                    "output": result.output != nil ? .string(result.output!) : .null
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "run_shortcut", params: name, result: "OK", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "SHORTCUT_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "run_shortcut", params: name, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // MARK: - Phase 4 Tools

        // POST /tools/screenshot
        server["/tools/screenshot"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            let body = self.parseJSONBody(request)
            let mode = body?["mode"] as? String ?? "screen"

            do {
                let result: (base64: String, width: Int, height: Int)

                if mode == "window", let pidValue = body?["pid"] as? Int {
                    result = try ScreenshotExecutor.captureWindow(pid: pid_t(pidValue))
                } else {
                    result = try ScreenshotExecutor.captureScreen()
                }

                let data: JSONValue = .object([
                    "base64_png": .string(result.base64),
                    "width": .int(result.width),
                    "height": .int(result.height),
                    "mode": .string(mode)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "screenshot", params: mode, result: "\(result.width)x\(result.height)", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "SCREENSHOT_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "screenshot", params: mode, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // MARK: - Phase 5B Tools

        // GET /tools/list_windows
        server["/tools/list_windows"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            let queryDict = Dictionary(request.queryParams, uniquingKeysWith: { _, last in last })
            let appName = queryDict["app_name"]

            let windows = WindowExecutor.listWindows(appName: appName)
            let resp = ToolResponse.ok(windows)
            self.actionLogger.log(tool: "list_windows", params: appName ?? "all", result: "\(windows.count) windows", success: true)
            return self.jsonResponse(resp)
        }

        // POST /tools/manage_window
        server["/tools/manage_window"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let pidValue = body["pid"] as? Int,
                  let action = body["action"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'pid' and 'action' in request body")
                self.actionLogger.log(tool: "manage_window", params: "invalid", result: "Missing pid/action", success: false)
                return self.jsonResponse(resp)
            }

            let x = body["x"] as? Double
            let y = body["y"] as? Double
            let width = body["width"] as? Double
            let height = body["height"] as? Double

            do {
                let success = try WindowExecutor.manageWindow(
                    pid: pid_t(pidValue),
                    action: action,
                    x: x, y: y,
                    width: width, height: height
                )
                let data: JSONValue = .object([
                    "success": .bool(success),
                    "action": .string(action),
                    "pid": .int(pidValue)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "manage_window", params: "\(action) pid:\(pidValue)", result: "OK", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "MANAGE_WINDOW_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "manage_window", params: "\(action) pid:\(pidValue)", result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // GET /tools/list_processes
        server["/tools/list_processes"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            let processes = ProcessExecutor.listProcesses()
            let resp = ToolResponse.ok(processes)
            self.actionLogger.log(tool: "list_processes", params: "", result: "\(processes.count) processes", success: true)
            return self.jsonResponse(resp)
        }

        // POST /tools/kill_process
        server["/tools/kill_process"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let pidValue = body["pid"] as? Int else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'pid' in request body")
                self.actionLogger.log(tool: "kill_process", params: "invalid", result: "Missing pid", success: false)
                return self.jsonResponse(resp)
            }

            let force = (body["force"] as? Bool) ?? false

            let killed = ProcessExecutor.killProcess(pid: pid_t(pidValue), force: force)
            let data: JSONValue = .object([
                "killed": .bool(killed),
                "pid": .int(pidValue),
                "force": .bool(force)
            ])
            let resp = ToolResponse.ok(data)
            self.actionLogger.log(tool: "kill_process", params: "pid:\(pidValue) force:\(force)", result: killed ? "Killed" : "Failed", success: killed)
            return self.jsonResponse(resp)
        }

        // MARK: - Phase 5C Tools

        // POST /tools/run_shell
        server["/tools/run_shell"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let command = body["command"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'command' in request body")
                self.actionLogger.log(tool: "run_shell", params: "invalid", result: "Missing command", success: false)
                return self.jsonResponse(resp)
            }

            let timeout = (body["timeout"] as? Double) ?? 30.0

            do {
                let result = try ShellExecutor.run(command: command, timeoutSeconds: timeout)
                let data: JSONValue = .object([
                    "stdout": .string(result.stdout),
                    "stderr": .string(result.stderr),
                    "exit_code": .int(Int(result.exitCode))
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "run_shell", params: command, result: "exit:\(result.exitCode)", success: result.exitCode == 0)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "SHELL_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "run_shell", params: command, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // POST /tools/file_read
        server["/tools/file_read"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let path = body["path"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'path' in request body")
                self.actionLogger.log(tool: "file_read", params: "invalid", result: "Missing path", success: false)
                return self.jsonResponse(resp)
            }

            do {
                let content = try FileExecutor.readFile(path: path)
                let data: JSONValue = .object([
                    "content": .string(content),
                    "path": .string(path),
                    "length": .int(content.count)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "file_read", params: path, result: "\(content.count) chars", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "FILE_READ_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "file_read", params: path, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // POST /tools/file_write
        server["/tools/file_write"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let path = body["path"] as? String,
                  let content = body["content"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'path' and 'content' in request body")
                self.actionLogger.log(tool: "file_write", params: "invalid", result: "Missing path/content", success: false)
                return self.jsonResponse(resp)
            }

            let append = (body["append"] as? Bool) ?? false

            do {
                try FileExecutor.writeFile(path: path, content: content, append: append)
                let data: JSONValue = .object([
                    "written": .bool(true),
                    "path": .string(path),
                    "append": .bool(append),
                    "length": .int(content.count)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "file_write", params: path, result: "Written \(content.count) chars", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "FILE_WRITE_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "file_write", params: path, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // POST /tools/file_list
        server["/tools/file_list"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let path = body["path"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'path' in request body")
                self.actionLogger.log(tool: "file_list", params: "invalid", result: "Missing path", success: false)
                return self.jsonResponse(resp)
            }

            do {
                let items = try FileExecutor.listDirectory(path: path)
                let resp = ToolResponse.ok(items)
                self.actionLogger.log(tool: "file_list", params: path, result: "\(items.count) items", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "FILE_LIST_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "file_list", params: path, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // POST /tools/file_info
        server["/tools/file_info"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let path = body["path"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'path' in request body")
                self.actionLogger.log(tool: "file_info", params: "invalid", result: "Missing path", success: false)
                return self.jsonResponse(resp)
            }

            do {
                let metadata = try FileExecutor.fileInfo(path: path)
                let resp = ToolResponse.ok(metadata)
                self.actionLogger.log(tool: "file_info", params: path, result: "exists:\(metadata.exists)", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "FILE_INFO_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "file_info", params: path, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // MARK: - Phase 5D Tools

        // GET /tools/system_info
        server["/tools/system_info"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            let info = SystemExecutor.getSystemInfo()
            let resp = ToolResponse.ok(info)
            self.actionLogger.log(tool: "system_info", params: "", result: info.osVersion, success: true)
            return self.jsonResponse(resp)
        }

        // POST /tools/menu_click
        server["/tools/menu_click"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            guard let body = self.parseJSONBody(request),
                  let path = body["path"] as? String else {
                let resp = ToolResponse<JSONValue>.error(code: "INVALID_REQUEST", message: "Missing 'path' in request body")
                self.actionLogger.log(tool: "menu_click", params: "invalid", result: "Missing path", success: false)
                return self.jsonResponse(resp)
            }

            do {
                let clicked = try AccessibilityExecutor.clickMenu(path: path)
                let data: JSONValue = .object([
                    "clicked": .bool(clicked),
                    "path": .string(path)
                ])
                let resp = ToolResponse.ok(data)
                self.actionLogger.log(tool: "menu_click", params: path, result: "Clicked", success: true)
                return self.jsonResponse(resp)
            } catch {
                let resp = ToolResponse<JSONValue>.error(code: "MENU_CLICK_FAILED", message: error.localizedDescription)
                self.actionLogger.log(tool: "menu_click", params: path, result: error.localizedDescription, success: false)
                return self.jsonResponse(resp)
            }
        }

        // GET /tools/list_apps
        server["/tools/list_apps"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            let apps = AppExecutor.listRunningApps()
            let resp = ToolResponse.ok(apps)
            self.actionLogger.log(tool: "list_apps", params: "", result: "\(apps.count) apps", success: true)
            return self.jsonResponse(resp)
        }

        // GET /logs — paginated action log query
        server["/logs"] = { [weak self] request in
            guard let self else { return .internalServerError }

            if let authError = self.checkAuth(request) {
                return authError
            }

            let queryDict = Dictionary(request.queryParams, uniquingKeysWith: { _, last in last })
            let limit = queryDict["limit"].flatMap(Int.init) ?? 100
            let offset = queryDict["offset"].flatMap(Int.init) ?? 0
            let toolFilter = queryDict["tool"]

            let entries = self.persistentLogStore.query(limit: limit, offset: offset, toolFilter: toolFilter)
            let total = self.persistentLogStore.count()

            let formatter = ISO8601DateFormatter()
            let entriesJson: [JSONValue] = entries.map { entry in
                .object([
                    "timestamp": .string(formatter.string(from: entry.timestamp)),
                    "tool_name": .string(entry.toolName),
                    "parameters": .string(entry.parameters),
                    "result": .string(entry.result),
                    "success": .bool(entry.success)
                ])
            }

            let data: JSONValue = .object([
                "entries": .array(entriesJson),
                "total": .int(total),
                "limit": .int(limit),
                "offset": .int(offset)
            ])

            let resp = ToolResponse.ok(data)
            return self.jsonResponse(resp)
        }
    }

    // MARK: - Helpers

    /// Checks the Authorization header. Returns an HttpResponse on failure, nil on success.
    private func checkAuth(_ request: HttpRequest) -> HttpResponse? {
        guard let authHeader = request.headers["authorization"] else {
            let resp = ToolResponse<JSONValue>.error(code: "UNAUTHORIZED", message: "Missing Authorization header")
            return jsonResponse(resp, statusCode: 401)
        }

        if !tokenManager.validateToken(authHeader) {
            let resp = ToolResponse<JSONValue>.error(code: "UNAUTHORIZED", message: "Invalid authentication token")
            return jsonResponse(resp, statusCode: 401)
        }

        return nil
    }

    /// Parses the request body as a JSON dictionary.
    private func parseJSONBody(_ request: HttpRequest) -> [String: Any]? {
        let data = Data(request.body)
        guard !data.isEmpty else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// Serializes an Encodable ToolResponse into an HttpResponse with the given status code.
    private func jsonResponse<T: Encodable>(_ response: ToolResponse<T>, statusCode: Int = 200) -> HttpResponse {
        let data = ResponseSerializer.toData(response)
        if statusCode == 200 {
            return .ok(.data(data, contentType: "application/json"))
        } else {
            let reason: String
            switch statusCode {
            case 400: reason = "Bad Request"
            case 401: reason = "Unauthorized"
            case 403: reason = "Forbidden"
            case 404: reason = "Not Found"
            case 500: reason = "Internal Server Error"
            default: reason = "Error"
            }
            return .raw(statusCode, reason, ["Content-Type": "application/json"]) { writer in
                try writer.write(data)
            }
        }
    }
}
