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

    /// Liest über `/usr/bin/security` statt direkt per `SecItemCopyMatching`.
    ///
    /// Claude Code schreibt seine Credentials selbst mit diesem Tool, deshalb ist
    /// es in ACL und Partitionsliste des Eintrags dauerhaft freigegeben
    /// (`apple-tool:`). Ein direkter Zugriff würde dagegen an den cdhash der App
    /// gebunden: Ohne Apple-Team-ID fragt macOS nach jedem neuen Build erneut,
    /// und zwar pro Account.
    private func readData() throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", serviceName, "-w"]
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            throw KeychainError.malformedPayload(message: "Could not run /usr/bin/security: \(error.localizedDescription)")
        }
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        switch process.terminationStatus {
        case 0:
            return SecurityToolOutput.decode(output)
        case SecurityToolOutput.itemNotFoundExitCode:
            throw KeychainError.notFound
        default:
            throw KeychainError.unexpectedStatus(process.terminationStatus)
        }
    }
}

/// Ausgabe von `security find-generic-password -w`: der Wert plus Zeilenumbruch.
/// Enthält der Wert nicht druckbare Bytes, gibt das Tool ihn als Hex aus.
enum SecurityToolOutput {
    /// Exit-Code für `errSecItemNotFound`.
    static let itemNotFoundExitCode: Int32 = 44

    static func decode(_ output: Data) -> Data {
        var text = String(decoding: output, as: UTF8.self)
        if text.hasSuffix("\n") { text.removeLast() }
        if let hex = hexData(text) { return hex }
        return Data(text.utf8)
    }

    private static let hexDigits = Set("0123456789abcdef".utf8)

    private static func hexData(_ text: String) -> Data? {
        let chars = Array(text.utf8)
        guard !chars.isEmpty, chars.count.isMultiple(of: 2), chars.allSatisfy(hexDigits.contains) else {
            return nil
        }
        var data = Data(capacity: chars.count / 2)
        for index in stride(from: 0, to: chars.count, by: 2) {
            guard let byte = UInt8(String(decoding: chars[index..<index + 2], as: UTF8.self), radix: 16) else {
                return nil
            }
            data.append(byte)
        }
        return data
    }
}
