import Foundation
import CryptoKit

/// Ein Claude-Code-Login, identifiziert über seinen Keychain-Eintrag.
///
/// Claude Code legt die OAuth-Credentials für das Standardverzeichnis (`~/.claude`)
/// unter `Claude Code-credentials` ab. Wird Claude Code mit `CLAUDE_CONFIG_DIR`
/// gestartet, hängt es die ersten 8 Hex-Zeichen von SHA-256 über den Pfad an:
/// `Claude Code-credentials-85d36865`.
struct ClaudeAccount: Identifiable, Equatable, Sendable {
    /// Keychain-Service-Name, zugleich stabile ID.
    let keychainService: String
    /// Konfigurationsverzeichnis (`nil` = Standard `~/.claude`).
    let configDir: String?
    /// `oauthAccount.organizationName` aus der zugehörigen `.claude.json`.
    let organizationName: String?
    /// Kurzes Kürzel für die Menüleiste, z. B. `DEV`.
    let shortName: String

    var id: String { keychainService }

    /// Anzeigename im Popover.
    var displayName: String {
        if let organizationName, !organizationName.isEmpty { return organizationName }
        if let configDir { return (configDir as NSString).lastPathComponent }
        return "Default"
    }
}

enum ClaudeKeychainService {
    static let base = "Claude Code-credentials"

    static func name(forConfigDir configDir: String?) -> String {
        guard let configDir else { return base }
        let digest = SHA256.hash(data: Data(configDir.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "\(base)-\(hex.prefix(8))"
    }
}

/// Findet alle Claude-Code-Logins des Nutzers. Reine Logik, Dateisystem und
/// Keychain sind injiziert (testbar).
struct AccountDiscovery {
    /// Home-Verzeichnis, z. B. `/Users/name`.
    let homeDirectory: String
    /// Namen der Einträge im Home-Verzeichnis, die Verzeichnisse sind.
    let listDirectories: (String) -> [String]
    /// Inhalt einer Datei oder `nil`.
    let readFile: (String) -> Data?
    /// Existiert ein Keychain-Eintrag mit diesem Service-Namen?
    let keychainItemExists: (String) -> Bool

    func discover() -> [ClaudeAccount] {
        var found: [(service: String, configDir: String?, org: String?)] = []

        let defaultService = ClaudeKeychainService.name(forConfigDir: nil)
        let defaultExists = keychainItemExists(defaultService)

        let customDirs = listDirectories(homeDirectory)
            .filter { $0.hasPrefix(".claude-") }
            .sorted()
            .map { "\(homeDirectory)/\($0)" }

        for dir in customDirs {
            let service = ClaudeKeychainService.name(forConfigDir: dir)
            guard keychainItemExists(service) else { continue }
            found.append((service, dir, organizationName(in: "\(dir)/.claude.json")))
        }

        // Standard-Account immer zuerst. Fehlt sein Keychain-Eintrag, wird er nur
        // aufgenommen, wenn es sonst nichts gibt: so bleibt die bekannte
        // „Keychain not found"-Fehlerkarte für Erstnutzer erhalten.
        if defaultExists || found.isEmpty {
            found.insert(
                (defaultService, nil, organizationName(in: "\(homeDirectory)/.claude.json")),
                at: 0
            )
        }

        let shortNames = AccountNaming.shortNames(
            for: found.map { ($0.org, $0.configDir) }
        )
        return zip(found, shortNames).map { entry, short in
            ClaudeAccount(
                keychainService: entry.service,
                configDir: entry.configDir,
                organizationName: entry.org,
                shortName: short
            )
        }
    }

    private func organizationName(in path: String) -> String? {
        guard let data = readFile(path),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = json["oauthAccount"] as? [String: Any],
              let name = oauth["organizationName"] as? String,
              !name.isEmpty
        else { return nil }
        return name
    }
}

/// Leitet eindeutige Kürzel aus Organisationsnamen ab:
/// „BRANDAD Development GmbH" + „BRANDAD Solutions GmbH" → `DEV`, `SOL`.
enum AccountNaming {
    private static let legalSuffixes: Set<String> = [
        "gmbh", "ag", "se", "kg", "ug", "gbr", "ohg", "ev", "inc", "llc",
        "ltd", "corp", "corporation", "co", "company", "plc", "bv", "sa", "sarl"
    ]

    static func shortNames(for entries: [(org: String?, configDir: String?)]) -> [String] {
        let tokenLists = entries.map { tokens(of: $0.org) }
        // Wörter, die in allen Namen vorkommen (z. B. „BRANDAD"), unterscheiden nicht.
        var common = Set<String>()
        if entries.count > 1, let first = tokenLists.first {
            common = Set(first.map { $0.lowercased() })
            for list in tokenLists.dropFirst() {
                common.formIntersection(list.map { $0.lowercased() })
            }
        }

        var names: [String] = entries.enumerated().map { index, entry in
            let distinctive = tokenLists[index].first { !common.contains($0.lowercased()) }
            if let word = distinctive ?? tokenLists[index].first {
                return abbreviate(word)
            }
            if let dir = entry.configDir {
                let suffix = (dir as NSString).lastPathComponent
                    .replacingOccurrences(of: ".claude-", with: "")
                if !suffix.isEmpty { return abbreviate(suffix) }
            }
            return "CC"
        }

        // Kollisionen auflösen: zweites, drittes … Vorkommen nummerieren.
        var seen: [String: Int] = [:]
        for i in names.indices {
            let count = seen[names[i], default: 0] + 1
            seen[names[i]] = count
            if count > 1 { names[i] += "\(count)" }
        }
        return names
    }

    private static func tokens(of name: String?) -> [String] {
        guard let name else { return [] }
        return name
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && !legalSuffixes.contains($0.lowercased()) }
    }

    private static func abbreviate(_ word: String) -> String {
        String(word.filter { $0.isLetter || $0.isNumber }.prefix(3)).uppercased()
    }
}
