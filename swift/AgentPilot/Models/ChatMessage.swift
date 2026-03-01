import Foundation

/// Represents a message in the chat interface.
struct ChatMessage: Identifiable {
    let id: UUID
    let timestamp: Date
    let role: Role
    let content: String
    var toolName: String?
    var toolInput: String?

    enum Role {
        case user
        case agent
        case toolCall
        case toolResult
        case error
    }

    init(id: UUID = UUID(), timestamp: Date = Date(), role: Role, content: String, toolName: String? = nil, toolInput: String? = nil) {
        self.id = id
        self.timestamp = timestamp
        self.role = role
        self.content = content
        self.toolName = toolName
        self.toolInput = toolInput
    }
}
