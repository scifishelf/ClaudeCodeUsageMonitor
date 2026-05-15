import SwiftUI

/// Farb-Schwellwerte aus PRD §4.4. `utilizationPercent` ist eine Prozentzahl im
/// Bereich 0–100 (das API-Schema liefert exakt diesen Wertebereich).
enum UsageColor {
    static func color(for utilizationPercent: Double) -> Color {
        if utilizationPercent >= 95 { return .red }
        if utilizationPercent >= 80 { return .orange }
        return .green
    }
}

/// String-Helfer für Reset-Countdown und Last-Updated-Anzeige.
///
/// Bewusst keine `RelativeDateTimeFormatter`-Nutzung: PRD §4.2 zeigt das Kompakt-Format
/// "Reset in 4h 23min" / "Reset in 2d 8h", das die System-Formatter so nicht liefern
/// (Locale-abhängig "vor 4 Std.").
enum UsageFormatting {
    static func resetCountdown(to date: Date?, now: Date) -> String {
        guard let date else { return "No active period" }
        let interval = date.timeIntervalSince(now)
        let timeString = formatResetTime(date)
        if interval <= 0 { return "Reset overdue" }
        if interval < 60 { return "Reset in <1min (\(timeString))" }

        let totalMinutes = Int(interval / 60)
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let minutes = totalMinutes % 60

        if days > 0 {
            return "Reset in \(days)d \(hours)h (\(timeString))"
        }
        if hours > 0 {
            return "Reset in \(hours)h \(minutes)min (\(timeString))"
        }
        return "Reset in \(minutes)min (\(timeString))"
    }

    private static let resetTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.timeZone = .current
        return f
    }()

    private static func formatResetTime(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return resetTimeFormatter.string(from: date)
        }
        let weekday = calendar.shortWeekdaySymbols[calendar.component(.weekday, from: date) - 1]
        return "\(weekday) \(resetTimeFormatter.string(from: date))"
    }

    static func lastUpdatedRelative(_ date: Date?, now: Date) -> String {
        guard let date else { return "never updated" }
        let interval = max(0, now.timeIntervalSince(date))
        let seconds = Int(interval)
        if seconds < 60 { return "\(seconds)s ago" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)min ago" }
        let hours = minutes / 60
        let remMin = minutes % 60
        return "\(hours)h \(remMin)min ago"
    }
}
