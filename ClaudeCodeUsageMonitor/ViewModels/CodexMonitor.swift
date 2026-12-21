import Foundation
import Observation

/// Liest das Codex-Kontingent im selben Takt wie die Claude-Accounts.
/// Ohne Codex bleibt `usage` `nil` und die UI blendet Codex aus.
@MainActor
@Observable
final class CodexMonitor {
    private(set) var usage: CodexUsage?

    private nonisolated let read: @Sendable () -> CodexUsage?
    private nonisolated let sleep: @Sendable (TimeInterval) async throws -> Void
    private var loopTask: Task<Void, Never>?

    nonisolated init(
        read: @escaping @Sendable () -> CodexUsage?,
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { interval in
            try await Task.sleep(nanoseconds: UInt64(max(0, interval) * 1_000_000_000))
        }
    ) {
        self.read = read
        self.sleep = sleep
    }

    func start() {
        guard loopTask == nil else { return }
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshNow()
                guard let sleep = self?.sleep else { return }
                do { try await sleep(UsageViewModel.regularInterval) } catch { return }
            }
        }
    }

    func stop() {
        loopTask?.cancel()
        loopTask = nil
    }

    /// Dateizugriff außerhalb des Main Actors, damit große Logs die UI nicht bremsen.
    func refreshNow() async {
        let read = self.read
        let result = await Task.detached(priority: .utility) { read() }.value
        if result != usage { usage = result }
    }
}

extension CodexMonitor {
    nonisolated static func live() -> CodexMonitor {
        let reader = CodexUsageReader(codexHome: CodexUsageReader.defaultHome())
        return CodexMonitor(read: {
            // Unter XCTest keine echten Logs lesen (siehe `AccountsStore.live()`).
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return nil }
            return reader.read()
        })
    }
}
