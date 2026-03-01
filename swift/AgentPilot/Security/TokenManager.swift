import Foundation
import Observation
import Security

/// Manages the API authentication token.
/// On first launch, generates a random 32-byte hex token and persists it in UserDefaults.
@Observable
final class TokenManager {
    private static let userDefaultsKey = "apiAuthToken"

    /// The current authentication token.
    var token: String

    init() {
        if let existing = UserDefaults.standard.string(forKey: Self.userDefaultsKey),
           !existing.isEmpty {
            self.token = existing
        } else {
            let generated = Self.generateToken()
            UserDefaults.standard.set(generated, forKey: Self.userDefaultsKey)
            self.token = generated
        }
    }

    /// Validates a Bearer token from an HTTP Authorization header.
    /// Expected format: "Bearer <token>"
    func validateToken(_ headerValue: String) -> Bool {
        let prefix = "Bearer "
        guard headerValue.hasPrefix(prefix) else { return false }
        let provided = String(headerValue.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        return provided == token
    }

    /// Regenerates the token and persists the new value.
    func regenerateToken() {
        let newToken = Self.generateToken()
        UserDefaults.standard.set(newToken, forKey: Self.userDefaultsKey)
        self.token = newToken
    }

    // MARK: - Private

    private static func generateToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}
