import Foundation
import Observation

/// Ein Account mit eigenem Refresh-Loop.
struct AccountMonitor: Identifiable {
    let account: ClaudeAccount
    let viewModel: UsageViewModel

    var id: String { account.id }
}

/// Hält alle erkannten Claude-Code-Accounts und je ein `UsageViewModel`.
/// Jeder Account hat Backoff und Fehlerzustand für sich, ein 429 bei einem
/// Account bremst den anderen nicht.
@MainActor
@Observable
final class AccountsStore {
    private(set) var monitors: [AccountMonitor] = []
    /// Codex-Kontingent, unabhängig von den Claude-Accounts.
    let codex: CodexMonitor

    private nonisolated let discover: @Sendable () -> [ClaudeAccount]
    private nonisolated let makeViewModel: @Sendable (ClaudeAccount) -> UsageViewModel
    private var isStarted = false

    nonisolated init(
        discover: @escaping @Sendable () -> [ClaudeAccount],
        makeViewModel: @escaping @Sendable (ClaudeAccount) -> UsageViewModel,
        codex: CodexMonitor = CodexMonitor(read: { nil })
    ) {
        self.discover = discover
        self.makeViewModel = makeViewModel
        self.codex = codex
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        rediscover()
        codex.start()
    }

    /// Erkennt Accounts neu. Bestehende ViewModels (gleicher Keychain-Service)
    /// bleiben erhalten, neue starten ihren Loop, entfallene werden gestoppt.
    func rediscover() {
        let accounts = discover()
        let existing = Dictionary(uniqueKeysWithValues: monitors.map { ($0.id, $0.viewModel) })

        let next = accounts.map { account in
            AccountMonitor(account: account, viewModel: existing[account.id] ?? makeViewModel(account))
        }
        let nextIDs = Set(next.map(\.id))
        for monitor in monitors where !nextIDs.contains(monitor.id) {
            monitor.viewModel.stop()
        }
        monitors = next
        if isStarted {
            for monitor in next where existing[monitor.id] == nil {
                monitor.viewModel.start()
            }
        }
    }

    /// Manueller Refresh: erst neu erkennen (z. B. nach neuem Login), dann alle
    /// Accounts parallel abfragen.
    func refreshAll() async {
        rediscover()
        await withTaskGroup(of: Void.self) { group in
            let codex = self.codex
            group.addTask { await codex.refreshNow() }
            for monitor in monitors {
                let vm = monitor.viewModel
                group.addTask { await vm.refreshNow() }
            }
        }
    }

    var isAnyLoading: Bool {
        monitors.contains { if case .loading = $0.viewModel.state { return true } else { return false } }
    }
}

extension AccountsStore {
    /// Produktiv-Konfiguration: echtes Home, echtes Keychain, echte API.
    nonisolated static func live() -> AccountsStore {
        AccountsStore(
            discover: {
                // Unter XCTest läuft die App als Test-Host. Ohne diesen Ausstieg
                // würde jeder Testlauf die Keychain lesen und Dialoge auslösen.
                if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
                    return []
                }
                let fm = FileManager.default
                let home = fm.homeDirectoryForCurrentUser.path
                return AccountDiscovery(
                    homeDirectory: home,
                    listDirectories: { path in
                        let names = (try? fm.contentsOfDirectory(atPath: path)) ?? []
                        return names.filter { name in
                            var isDir: ObjCBool = false
                            return fm.fileExists(atPath: "\(path)/\(name)", isDirectory: &isDir) && isDir.boolValue
                        }
                    },
                    readFile: { fm.contents(atPath: $0) },
                    keychainItemExists: { KeychainService.itemExists(service: $0) }
                ).discover()
            },
            makeViewModel: { account in
                UsageViewModel(
                    api: UsageAPIService(),
                    keychain: KeychainService(serviceName: account.keychainService)
                )
            },
            codex: .live()
        )
    }
}
