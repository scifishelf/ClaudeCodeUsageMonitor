import Foundation

struct UsageLimits: Equatable {
    let fiveHour: Window
    let sevenDay: Window
    let sevenDayOpus: Window?
    /// Modellbezogene Anteile am Wochenlimit (z. B. Fable). Leer, wenn die API
    /// keine liefert.
    var weeklyShares: [WeeklyShare] = []

    struct Window: Codable, Equatable {
        let utilization: Double
        let resetsAt: Date?

        enum CodingKeys: String, CodingKey {
            case utilization
            case resetsAt = "resets_at"
        }
    }

    /// Ein Modell mit eigenem Wochenkontingent innerhalb des Gesamtlimits.
    struct WeeklyShare: Equatable, Identifiable {
        let key: String
        let displayName: String
        /// Auslastung des modelleigenen Limits in Prozent.
        let limitUtilization: Double
        /// Verbrauch des Modells in Prozent des gesamten Wochenlimits.
        let usedPercentOfWeekly: Double
        /// Obergrenze des Modells in Prozent des gesamten Wochenlimits.
        let allowancePercentOfWeekly: Double?

        var id: String { key }
    }
}

// Decodable in der Extension, damit der memberwise Initializer erhalten bleibt.
extension UsageLimits: Decodable {
    private enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
        case sevenDayOpus = "seven_day_opus"
        case limits
        case weeklyScopedShares = "weekly_scoped_shares"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fiveHour = try c.decode(Window.self, forKey: .fiveHour)
        sevenDay = try c.decode(Window.self, forKey: .sevenDay)
        sevenDayOpus = try c.decodeIfPresent(Window.self, forKey: .sevenDayOpus)
        // Die Anteile sind Zusatzinfo eines undokumentierten Endpunkts: Ein
        // unerwartetes Format darf die Kernanzeige nicht brechen.
        let entries = (try? c.decodeIfPresent([LimitEntry].self, forKey: .limits)) ?? nil
        let shares = (try? c.decodeIfPresent([ShareEntry].self, forKey: .weeklyScopedShares)) ?? nil
        weeklyShares = Self.makeShares(entries: entries ?? [], shares: shares ?? [])
    }

    /// `weekly_scoped_shares` verweist per Index auf den passenden Eintrag in `limits`.
    private static func makeShares(entries: [LimitEntry], shares: [ShareEntry]) -> [WeeklyShare] {
        shares.compactMap { share in
            guard entries.indices.contains(share.limitIndex) else { return nil }
            let entry = entries[share.limitIndex]
            guard entry.kind == "weekly_scoped" else { return nil }
            let name = entry.scope?.model?.displayName ?? entry.scopeKey ?? "Model"
            return WeeklyShare(
                key: entry.scopeKey ?? name,
                displayName: name,
                limitUtilization: entry.percentPrecise ?? entry.percent ?? 0,
                usedPercentOfWeekly: share.usedPercentOfWeekly,
                allowancePercentOfWeekly: share.allowancePercentOfWeekly
            )
        }
    }

    private struct LimitEntry: Decodable {
        let kind: String?
        let percent: Double?
        let percentPrecise: Double?
        let scopeKey: String?
        let scope: Scope?

        enum CodingKeys: String, CodingKey {
            case kind, percent, scope
            case percentPrecise = "percent_precise"
            case scopeKey = "scope_key"
        }

        struct Scope: Decodable {
            let model: Model?
        }

        struct Model: Decodable {
            let displayName: String?

            enum CodingKeys: String, CodingKey {
                case displayName = "display_name"
            }
        }
    }

    private struct ShareEntry: Decodable {
        let limitIndex: Int
        let usedPercentOfWeekly: Double
        let allowancePercentOfWeekly: Double?

        enum CodingKeys: String, CodingKey {
            case limitIndex = "limit_index"
            case usedPercentOfWeekly = "used_percent_of_weekly"
            case allowancePercentOfWeekly = "allowance_percent_of_weekly"
        }
    }
}

enum UsageLimitsDecoder {
    static func make() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = ISO8601Parsing.parse(raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported ISO8601 timestamp: \(raw)"
            )
        }
        return decoder
    }
}

enum ISO8601Parsing {
    /// Parses ISO8601 strings with optional fractional seconds of arbitrary length
    /// (the API emits microseconds, e.g. "2025-11-04T04:59:59.943648+00:00").
    /// Strategy: try the standard fractional-seconds parser, then truncate
    /// fractional seconds to 3 digits and retry, then fall back to no fractional seconds.
    static func parse(_ string: String) -> Date? {
        if let date = formatterWithFractional.date(from: string) {
            return date
        }
        let truncated = truncateFractionalSeconds(string, toDigits: 3)
        if truncated != string, let date = formatterWithFractional.date(from: truncated) {
            return date
        }
        if let date = formatterPlain.date(from: string) {
            return date
        }
        return nil
    }

    private static let formatterWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let formatterPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static func truncateFractionalSeconds(_ string: String, toDigits limit: Int) -> String {
        guard let dotIdx = string.firstIndex(of: ".") else { return string }
        let afterDot = string.index(after: dotIdx)
        var cursor = afterDot
        while cursor < string.endIndex, string[cursor].isNumber {
            cursor = string.index(after: cursor)
        }
        let digits = string.distance(from: afterDot, to: cursor)
        guard digits > limit else { return string }
        let keepEnd = string.index(afterDot, offsetBy: limit)
        return String(string[..<keepEnd]) + String(string[cursor...])
    }
}
