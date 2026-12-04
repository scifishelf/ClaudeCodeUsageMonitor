import Foundation
import Security

struct ClaudeAiOAuthPayload: Decodable, Equatable {
    let accessToken: String
    let refreshToken: String?
    let expiresAt: Int?
}

enum KeychainError: Error, Equatable {
    case notFound
    case accessDenied
    case malformedPayload(message: String)
    case unexpectedStatus(OSStatus)

    static func == (lhs: KeychainError, rhs: KeychainError) -> Bool {
        switch (lhs, rhs) {
        case (.notFound, .notFound): return true
        case (.accessDenied, .accessDenied): return true
        case let (.malformedPayload(a), .malformedPayload(b)): return a == b
        case let (.unexpectedStatus(a), .unexpectedStatus(b)): return a == b
        default: return false
        }
    }
}

/// Reine, vom Keychain unabhängige Parser-Funktion. Wird isoliert getestet (Phase 3).
enum KeychainPayloadParser {
    private struct Envelope: Decodable {
        let claudeAiOauth: ClaudeAiOAuthPayload
    }

    static func parse(_ data: Data) throws -> ClaudeAiOAuthPayload {
        do {
            return try JSONDecoder().decode(Envelope.self, from: data).claudeAiOauth
        } catch {
            throw KeychainError.malformedPayload(message: String(describing: error))
        }
    }
}

protocol KeychainReading: Sendable {
    func readAccessToken() throws -> String
}

struct KeychainService: KeychainReading {
    /// Keychain-Service des Accounts, siehe `ClaudeKeychainService`.
    let serviceName: String

    init(serviceName: String = ClaudeKeychainService.base) {
        self.serviceName = serviceName
    }

    /// Prüft nur die Existenz (Attribute, keine Daten): löst keinen
    /// Zugriffsdialog aus.
    static func itemExists(service: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess
    }

    /// Liest das OAuth-Payload bei jedem Aufruf frisch aus dem Keychain
    /// (kein Cache — Token-Rotation durch Claude Code, PRD §9).
    func readPayload() throws -> ClaudeAiOAuthPayload {
        let data = try readData()
        return try KeychainPayloadParser.parse(data)
    }

    func readAccessToken() throws -> String {
        try readPayload().accessToken
    }

    private func readData() throws -> Data {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        switch status {
        case errSecSuccess:
            guard let data = item as? Data else {
                throw KeychainError.malformedPayload(message: "Keychain item is not Data")
            }
            return data
        case errSecItemNotFound:
            throw KeychainError.notFound
        case errSecAuthFailed,
             errSecInteractionNotAllowed,
             errSecUserCanceled,
             errSecMissingEntitlement:
            throw KeychainError.accessDenied
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }
}
