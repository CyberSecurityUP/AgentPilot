import Foundation

/// Represents a single logged tool invocation.
struct ActionLogEntry: Identifiable, Sendable {
    let id: UUID
    let timestamp: Date
    let toolName: String
    let parameters: String
    let result: String
    let success: Bool

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        toolName: String,
        parameters: String,
        result: String,
        success: Bool
    ) {
        self.id = id
        self.timestamp = timestamp
        self.toolName = toolName
        self.parameters = parameters
        self.result = result
        self.success = success
    }
}
