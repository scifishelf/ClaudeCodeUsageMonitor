import XCTest
@testable import ClaudeCodeUsageMonitor

final class AccountDiscoveryTests: XCTestCase {

    private let home = "/Users/test"

    private func claudeJSON(org: String) -> Data {
        Data(#"{"oauthAccount":{"organizationName":"\#(org)"}}"#.utf8)
    }

    private func discovery(
        dirs: [String],
        files: [String: Data] = [:],
        keychain: Set<String>
    ) -> AccountDiscovery {
        AccountDiscovery(
            homeDirectory: home,
            listDirectories: { _ in dirs },
            readFile: { files[$0] },
            keychainItemExists: { keychain.contains($0) }
        )
    }

    // MARK: - Keychain-Service-Name

    func test_serviceName_default() {
        XCTAssertEqual(ClaudeKeychainService.name(forConfigDir: nil), "Claude Code-credentials")
    }

    func test_serviceName_customDir_usesFirst8HexOfSHA256() {
        // Wert gegen `printf '%s' <pfad> | shasum -a 256` geprüft.
        XCTAssertEqual(
            ClaudeKeychainService.name(forConfigDir: "/Users/ansgar.simon/.claude-solutions"),
            "Claude Code-credentials-85d36865"
        )
    }

    // MARK: - Discovery

    func test_twoAccounts_defaultFirst_withOrgNamesAndShortNames() {
        let solDir = "\(home)/.claude-solutions"
        let solService = ClaudeKeychainService.name(forConfigDir: solDir)
        let accounts = discovery(
            dirs: [".claude", ".claude-solutions", ".config"],
            files: [
                "\(home)/.claude.json": claudeJSON(org: "BRANDAD Development GmbH"),
                "\(solDir)/.claude.json": claudeJSON(org: "BRANDAD Solutions GmbH")
            ],
            keychain: ["Claude Code-credentials", solService]
        ).discover()

        XCTAssertEqual(accounts.map(\.keychainService), ["Claude Code-credentials", solService])
        XCTAssertEqual(accounts.map(\.configDir), [nil, solDir])
        XCTAssertEqual(accounts.map(\.organizationName), ["BRANDAD Development GmbH", "BRANDAD Solutions GmbH"])
        XCTAssertEqual(accounts.map(\.shortName), ["DEV", "SOL"])
    }

    func test_customDirWithoutKeychainItem_isSkipped() {
        let accounts = discovery(
            dirs: [".claude-old"],
            keychain: ["Claude Code-credentials"]
        ).discover()

        XCTAssertEqual(accounts.map(\.keychainService), ["Claude Code-credentials"])
    }

    func test_onlyCustomAccount_defaultOmitted() {
        let dir = "\(home)/.claude-work"
        let service = ClaudeKeychainService.name(forConfigDir: dir)
        let accounts = discovery(dirs: [".claude-work"], keychain: [service]).discover()

        XCTAssertEqual(accounts.map(\.keychainService), [service])
    }

    func test_nothingFound_fallsBackToDefault_soErrorCardShows() {
        let accounts = discovery(dirs: [], keychain: []).discover()

        XCTAssertEqual(accounts.map(\.keychainService), ["Claude Code-credentials"])
        XCTAssertEqual(accounts.first?.displayName, "Default")
    }

    func test_malformedClaudeJSON_yieldsNilOrgName() {
        let accounts = discovery(
            dirs: [],
            files: ["\(home)/.claude.json": Data("not json".utf8)],
            keychain: ["Claude Code-credentials"]
        ).discover()

        XCTAssertNil(accounts.first?.organizationName)
    }

    // MARK: - Kürzel

    func test_shortNames_dropCommonWordsAndLegalSuffixes() {
        let names = AccountNaming.shortNames(for: [
            ("BRANDAD Development GmbH", nil),
            ("BRANDAD Solutions GmbH", nil)
        ])
        XCTAssertEqual(names, ["DEV", "SOL"])
    }

    func test_shortNames_singleAccount_usesFirstWord() {
        XCTAssertEqual(AccountNaming.shortNames(for: [("Acme Inc.", nil)]), ["ACM"])
    }

    func test_shortNames_missingOrg_fallsBackToConfigDirSuffix() {
        let names = AccountNaming.shortNames(for: [
            (nil, nil),
            (nil, "/Users/x/.claude-private")
        ])
        XCTAssertEqual(names, ["CC", "PRI"])
    }

    func test_shortNames_collisions_areNumbered() {
        let names = AccountNaming.shortNames(for: [
            ("Solar GmbH", nil),
            ("Solutions GmbH", nil)
        ])
        XCTAssertEqual(names, ["SOL", "SOL2"])
    }

    func test_shortNames_identicalOrgNames_stillUnique() {
        let names = AccountNaming.shortNames(for: [
            ("Acme GmbH", nil),
            ("Acme GmbH", nil)
        ])
        XCTAssertEqual(names, ["ACM", "ACM2"])
    }
}
