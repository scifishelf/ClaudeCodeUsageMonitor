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
        guard let date else { return "Kein aktiver Zeitraum" }
        let interval = date.timeIntervalSince(now)
        if interval <= 0 { return "Reset überfällig" }
        if interval < 60 { return "Reset in <1min" }

        let totalMinutes = Int(interval / 60)
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let minutes = totalMinutes % 60

        if days > 0 {
            return "Reset in \(days)d \(hours)h"
        }
        if hours > 0 {
            return "Reset in \(hours)h \(minutes)min"
        }
        return "Reset in \(minutes)min"
    }

    static func lastUpdatedRelative(_ date: Date?, now: Date) -> String {
        guard let date else { return "noch nie aktualisiert" }
        let interval = max(0, now.timeIntervalSince(date))
        let seconds = Int(interval)
        if seconds < 60 { return "vor \(seconds)s" }
        let minutes = seconds / 60
        if minutes < 60 { return "vor \(minutes)min" }
        let hours = minutes / 60
        let remMin = minutes % 60
        return "vor \(hours)h \(remMin)min"
    }
}
