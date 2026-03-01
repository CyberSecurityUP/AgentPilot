import Foundation
import Observation

@Observable
final class AgentClient {
    var isConnected = false
    var isProcessing = false
    var messages: [ChatMessage] = []
    var agentPort: UInt16 = 8421

    private var currentTask: URLSessionDataTask?

    var baseURL: String { "http://127.0.0.1:\(agentPort)" }

    /// Check if the Python agent is running
    func checkHealth() async -> Bool {
        guard let url = URL(string: "\(baseURL)/health") else { return false }
        do {
            let (_, response) = try await URLSession.shared.data(from: url)
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                isConnected = true
                return true
            }
        } catch {}
        isConnected = false
        return false
    }

    /// Send a chat message to the agent and process SSE response
    func sendMessage(_ text: String) async {
        // Add user message
        let userMsg = ChatMessage(role: .user, content: text)
        await MainActor.run { messages.append(userMsg) }

        guard let url = URL(string: "\(baseURL)/chat") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["message": text])

        await MainActor.run { isProcessing = true }

        do {
            let (bytes, _) = try await URLSession.shared.bytes(for: request)

            var currentEvent = ""
            var currentData = ""

            for try await line in bytes.lines {
                if line.hasPrefix("event: ") {
                    currentEvent = String(line.dropFirst(7))
                } else if line.hasPrefix("data: ") {
                    currentData = String(line.dropFirst(6))

                    await processSSEEvent(event: currentEvent, data: currentData)
                    currentEvent = ""
                    currentData = ""
                }
            }
        } catch {
            let errMsg = ChatMessage(role: .error, content: "Connection error: \(error.localizedDescription)")
            await MainActor.run { messages.append(errMsg) }
        }

        await MainActor.run { isProcessing = false }
    }

    private func processSSEEvent(event: String, data: String) async {
        guard let jsonData = data.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { return }

        await MainActor.run {
            switch event {
            case "thinking":
                let text = json["text"] as? String ?? ""
                messages.append(ChatMessage(role: .agent, content: text))
            case "tool_call":
                let name = json["name"] as? String ?? "unknown"
                let input = json["input"] as? [String: Any] ?? [:]
                let inputStr: String
                if let inputData = try? JSONSerialization.data(withJSONObject: input),
                   let str = String(data: inputData, encoding: .utf8) {
                    inputStr = str
                } else {
                    inputStr = "{}"
                }
                messages.append(ChatMessage(role: .toolCall, content: "Calling \(name)", toolName: name, toolInput: inputStr))
            case "tool_result":
                let name = json["name"] as? String ?? "unknown"
                let resultDict = json["result"] as? [String: Any]
                let resultStr: String
                if let dict = resultDict,
                   let resultData = try? JSONSerialization.data(withJSONObject: dict),
                   let str = String(data: resultData, encoding: .utf8) {
                    resultStr = str
                } else {
                    resultStr = "OK"
                }
                messages.append(ChatMessage(role: .toolResult, content: resultStr, toolName: name))
            case "message":
                let text = json["text"] as? String ?? ""
                messages.append(ChatMessage(role: .agent, content: text))
            case "error":
                let text = json["text"] as? String ?? "Unknown error"
                messages.append(ChatMessage(role: .error, content: text))
            case "done":
                break
            default:
                break
            }
        }
    }

    /// Stop the currently running agent task
    func stopAgent() async {
        guard let url = URL(string: "\(baseURL)/stop") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        _ = try? await URLSession.shared.data(for: request)
    }

    /// Clear chat history
    func clearMessages() {
        messages.removeAll()
    }
}
