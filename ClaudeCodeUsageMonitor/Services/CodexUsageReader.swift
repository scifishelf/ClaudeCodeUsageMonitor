import Foundation

/// Findet das jüngste Codex-Kontingent in den lokalen Session-Logs.
///
/// Kein Netzwerk, kein Token: Codex protokolliert die Limits bei jedem Turn.
/// Die Werte sind daher so aktuell wie der letzte Codex-Turn, was genügt, weil
/// sich der Verbrauch nur durch Codex-Nutzung ändert.
struct CodexUsageReader: Sendable {
    let codexHome: URL

    /// So viele der zuletzt geänderten Logs werden durchsucht.
    static let maxFiles = 5
    /// Erst nur das Dateiende lesen: Logs werden mehrere MB groß, das letzte
    /// `token_count`-Event steht fast immer ganz hinten.
    static let tailBytes = 256 * 1024

    /// `CODEX_HOME` wie in Codex selbst, sonst `~/.codex`.
    static func defaultHome(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let custom = environment["CODEX_HOME"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex", isDirectory: true)
    }

    /// `nil`, wenn Codex nicht installiert ist oder noch kein Limit protokolliert hat.
    func read() -> CodexUsage? {
        for file in recentSessionFiles() {
            if let usage = lastUsage(in: file) { return usage }
        }
        return nil
    }

    func recentSessionFiles() -> [URL] {
        let sessions = codexHome.appendingPathComponent("sessions", isDirectory: true)
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: sessions,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var files: [(url: URL, modified: Date)] = []
        for case let url as URL in enumerator where url.pathExtension == "jsonl" {
            let values = try? url.resourceValues(forKeys: Set(keys))
            guard values?.isRegularFile == true else { continue }
            files.append((url, values?.contentModificationDate ?? .distantPast))
        }
        return files
            .sorted { $0.modified > $1.modified }
            .prefix(Self.maxFiles)
            .map(\.url)
    }

    func lastUsage(in file: URL) -> CodexUsage? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }

        let tailStart = size > UInt64(Self.tailBytes) ? size - UInt64(Self.tailBytes) : 0
        if let usage = usage(handle: handle, from: tailStart) { return usage }
        // Lange Turns ohne Limit-Event am Ende: dann die ganze Datei.
        guard tailStart > 0 else { return nil }
        return usage(handle: handle, from: 0)
    }

    private func usage(handle: FileHandle, from offset: UInt64) -> CodexUsage? {
        guard (try? handle.seek(toOffset: offset)) != nil,
              let data = try? handle.readToEnd()
        else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        // Mitten im Log beginnt der Ausschnitt in einer angeschnittenen Zeile.
        let body: Substring
        if offset > 0, let newline = text.firstIndex(of: "\n") {
            body = text[text.index(after: newline)...]
        } else {
            body = text[...]
        }
        return CodexUsageParser.lastUsage(in: body)
    }
}
