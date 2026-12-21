import Foundation

/// Codex-Kontingent, wie Codex es nach jedem Turn in seine Session-Logs schreibt
/// (`~/.codex/sessions/**/*.jsonl`, Event `token_count` mit `rate_limits`).
///
/// Je nach Plan gibt es ein oder zwei Fenster: z. B. Team mit 5 Stunden
/// (`primary`) und Woche (`secondary`), Business Pro Lite nur mit der Woche.
struct CodexUsage: Equatable {
    struct Window: Equatable {
        let usedPercent: Double
        let windowMinutes: Int?
        let resetsAt: Date?

        /// Ein abgelaufenes Fenster ist leer, auch wenn Codex seitdem nicht
        /// lief und das Log noch den alten Wert enthält.
        func current(at now: Date) -> Window {
            guard let resetsAt, resetsAt <= now else { return self }
            return Window(usedPercent: 0, windowMinutes: windowMinutes, resetsAt: nil)
        }

        var title: String {
            guard let windowMinutes, windowMinutes > 0 else { return "Usage Limit" }
            switch windowMinutes {
            case 300: return "5-Hour Session"
            case 10080: return "Weekly Limit"
            case let m where m % 1440 == 0: return "\(m / 1440)-Day Limit"
            case let m where m % 60 == 0: return "\(m / 60)-Hour Limit"
            default: return "\(windowMinutes)-Minute Limit"
            }
        }
    }

    /// Vorhandene Fenster in Codex-Reihenfolge (`primary`, dann `secondary`).
    let windows: [Window]
    let planType: String?
    /// Zeitpunkt des Codex-Turns, der die Werte geschrieben hat.
    let observedAt: Date?

    func current(at now: Date) -> CodexUsage {
        CodexUsage(windows: windows.map { $0.current(at: now) }, planType: planType, observedAt: observedAt)
    }

    /// `self_serve_business_prolite` → `Business Prolite`, `team` → `Team`.
    var planDisplayName: String? {
        guard let planType, !planType.isEmpty else { return nil }
        var raw = planType
        if raw.hasPrefix("self_serve_") { raw.removeFirst("self_serve_".count) }
        return raw
            .split(separator: "_")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }
}

/// Liest das Kontingent aus Zeilen eines Codex-Session-Logs.
enum CodexUsageParser {
    /// Nur das allgemeine Codex-Limit zählt. Fehlt die ID (ältere Codex-Versionen),
    /// gilt der Eintrag ebenfalls.
    static let limitID = "codex"

    /// Letzter gültiger Eintrag im Text, von hinten gesucht.
    static func lastUsage(in text: Substring) -> CodexUsage? {
        for line in text.split(separator: "\n", omittingEmptySubsequences: true).reversed() {
            // Billiger Vorfilter: Die meisten Zeilen sind Nachrichten oder Tool-Ausgaben.
            guard line.contains("\"rate_limits\"") else { continue }
            if let usage = parse(line: line) { return usage }
        }
        return nil
    }

    static func parse<S: StringProtocol>(line: S) -> CodexUsage? {
        guard let data = String(line).data(using: .utf8),
              let entry = try? JSONDecoder().decode(LogLine.self, from: data),
              entry.payload?.type == "token_count",
              let limits = entry.payload?.rateLimits
        else { return nil }
        if let id = limits.limitID, id != limitID { return nil }

        let windows = [limits.primary, limits.secondary].compactMap { $0 }.map { w in
            CodexUsage.Window(
                usedPercent: w.usedPercent,
                windowMinutes: w.windowMinutes,
                resetsAt: w.resetsAt.map { Date(timeIntervalSince1970: $0) }
            )
        }
        guard !windows.isEmpty else { return nil }
        return CodexUsage(
            windows: windows,
            planType: limits.planType,
            observedAt: entry.timestamp.flatMap(parseTimestamp)
        )
    }

    private static func parseTimestamp(_ value: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = f.date(from: value) { return date }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: value)
    }

    // MARK: - Log-Format

    private struct LogLine: Decodable {
        let timestamp: String?
        let payload: Payload?
    }

    private struct Payload: Decodable {
        let type: String?
        let rateLimits: RateLimits?

        enum CodingKeys: String, CodingKey {
            case type
            case rateLimits = "rate_limits"
        }
    }

    private struct RateLimits: Decodable {
        let limitID: String?
        let primary: RawWindow?
        let secondary: RawWindow?
        let planType: String?

        enum CodingKeys: String, CodingKey {
            case limitID = "limit_id"
            case primary, secondary
            case planType = "plan_type"
        }
    }

    private struct RawWindow: Decodable {
        let usedPercent: Double
        let windowMinutes: Int?
        let resetsAt: TimeInterval?

        enum CodingKeys: String, CodingKey {
            case usedPercent = "used_percent"
            case windowMinutes = "window_minutes"
            case resetsAt = "resets_at"
        }
    }
}
