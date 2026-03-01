import Foundation

/// Response payload for the /health endpoint.
struct HealthResponse: Encodable {
    let permissions: Permissions
    let version: String

    struct Permissions: Encodable {
        let accessibility: Bool
        let screenRecording: Bool
    }
}
