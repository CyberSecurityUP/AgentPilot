import Foundation

// MARK: - JSONValue

/// A type-erased JSON value for dynamic encoding.
enum JSONValue: Encodable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case null
    case array([JSONValue])
    case object([String: JSONValue])

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .int(let value):
            try container.encode(value)
        case .double(let value):
            try container.encode(value)
        case .bool(let value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        case .array(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        }
    }
}

// MARK: - ToolResponse

/// Generic JSON response envelope for all tool endpoints.
struct ToolResponse<T: Encodable>: Encodable {
    let success: Bool
    let data: T?
    let error: ErrorDetail?

    struct ErrorDetail: Encodable {
        let code: String
        let message: String
    }

    static func ok(_ data: T) -> ToolResponse {
        ToolResponse(success: true, data: data, error: nil)
    }

    static func error(code: String, message: String) -> ToolResponse {
        ToolResponse(success: false, data: nil, error: ErrorDetail(code: code, message: message))
    }
}

// MARK: - Serialization Helpers

enum ResponseSerializer {
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    static func toData<T: Encodable>(_ response: ToolResponse<T>) -> Data {
        (try? encoder.encode(response)) ?? Data("{}".utf8)
    }

    static func toString<T: Encodable>(_ response: ToolResponse<T>) -> String {
        String(data: toData(response), encoding: .utf8) ?? "{}"
    }
}
