import Foundation

struct UsageLimits: Codable, Equatable {
    let fiveHour: Window
    let sevenDay: Window
    let sevenDayOpus: Window?

    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
        case sevenDayOpus = "seven_day_opus"
    }

    struct Window: Codable, Equatable {
        let utilization: Double
        let resetsAt: Date?

        enum CodingKeys: String, CodingKey {
            case utilization
            case resetsAt = "resets_at"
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
