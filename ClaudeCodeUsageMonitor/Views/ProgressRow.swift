import SwiftUI

struct ProgressRow: View {
    let title: String
    let utilizationPercent: Double
    let resetsAt: Date?
    /// Modellanteile (z. B. Fable), die als Segment im selben Balken liegen.
    var shares: [UsageLimits.WeeklyShare] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.subheadline)
                Spacer()
                Text(percentLabel)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            UsageBar(
                fraction: clampedValue,
                color: UsageColor.color(for: utilizationPercent),
                segments: segments
            )
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(UsageFormatting.resetCountdown(to: resetsAt, now: ctx.date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
                ForEach(Array(shares.enumerated()), id: \.element.id) { index, share in
                    ShareLegend(share: share, color: ShareColor.color(at: index))
                }
            }
        }
    }

    private var clampedValue: Double {
        min(max(utilizationPercent / 100.0, 0), 1)
    }

    private var percentLabel: String {
        "\(Int(utilizationPercent.rounded()))%"
    }

    private var segments: [UsageBar.Segment] {
        shares.enumerated().map { index, share in
            UsageBar.Segment(
                id: share.id,
                fraction: min(max(share.usedPercentOfWeekly / 100.0, 0), 1),
                allowance: share.allowancePercentOfWeekly.map { $0 / 100.0 },
                color: ShareColor.color(at: index)
            )
        }
    }
}

/// Feste Kennfarben der Modellanteile, bewusst außerhalb der Ampelfarben.
enum ShareColor {
    private static let palette: [Color] = [.purple, .teal, .indigo]

    static func color(at index: Int) -> Color {
        palette[index % palette.count]
    }
}

// MARK: - Balken

/// Fortschrittsbalken mit optionalen Segmenten. Die Segmente liegen links im
/// gefüllten Teil, der Rest behält die Ampelfarbe. Ein Strich markiert die
/// Obergrenze eines Segments: Erreicht das Segment ihn, ist dessen Kontingent leer.
struct UsageBar: View {
    struct Segment: Identifiable {
        let id: String
        let fraction: Double
        let allowance: Double?
        let color: Color
    }

    let fraction: Double
    let color: Color
    var segments: [Segment] = []

    private let height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                ZStack(alignment: .leading) {
                    Rectangle().fill(color)
                    HStack(spacing: 0) {
                        ForEach(segments) { segment in
                            Rectangle()
                                .fill(segment.color)
                                .frame(width: width * segment.fraction)
                        }
                    }
                }
                // Mindestbreite: auch 0 % bleibt als Punkt sichtbar.
                .frame(width: max(width * fraction, height), alignment: .leading)
                .clipShape(Capsule())
            }
            .overlay(alignment: .leading) {
                ForEach(segments) { segment in
                    if let allowance = segment.allowance, allowance > 0, allowance < 1 {
                        Capsule()
                            .fill(Color.primary.opacity(0.6))
                            .frame(width: 2, height: height + 6)
                            .offset(x: width * allowance - 1)
                    }
                }
            }
            .animation(.easeOut(duration: 0.35), value: fraction)
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int((fraction * 100).rounded())) percent")
    }
}

// MARK: - Legende

private struct ShareLegend: View {
    let share: UsageLimits.WeeklyShare
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text("\(share.displayName) \(Int(share.limitUtilization.rounded()))%")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(textStyle)
                .lineLimit(1)
        }
        .help(helpText)
    }

    /// Ab der Warnschwelle übernimmt die Zahl die Ampelfarbe des Modell-Limits.
    private var textStyle: AnyShapeStyle {
        share.limitUtilization >= 80
            ? AnyShapeStyle(UsageColor.color(for: share.limitUtilization))
            : AnyShapeStyle(.secondary)
    }

    private var helpText: String {
        let used = Int(share.usedPercentOfWeekly.rounded())
        let limit = Int(share.limitUtilization.rounded())
        guard let allowance = share.allowancePercentOfWeekly else {
            return "\(share.displayName): \(limit)% of its own weekly limit, \(used)% of the overall weekly limit."
        }
        return "\(share.displayName): \(limit)% of its own weekly limit. That is \(used)% of the overall weekly limit, the marker shows its cap at \(Int(allowance.rounded()))%."
    }
}

#Preview {
    VStack(spacing: 14) {
        ProgressRow(
            title: "5-Stunden-Session",
            utilizationPercent: 6,
            resetsAt: Date().addingTimeInterval(4 * 3600 + 23 * 60)
        )
        ProgressRow(
            title: "Wochenlimit (alle Modelle)",
            utilizationPercent: 41,
            resetsAt: Date().addingTimeInterval(2 * 86400 + 8 * 3600),
            shares: [
                .init(key: "fable", displayName: "Fable", limitUtilization: 40, usedPercentOfWeekly: 20, allowancePercentOfWeekly: 50)
            ]
        )
        ProgressRow(
            title: "Wochenlimit (Opus)",
            utilizationPercent: 0,
            resetsAt: nil
        )
        ProgressRow(
            title: "Hoch (orange)",
            utilizationPercent: 85,
            resetsAt: Date().addingTimeInterval(45 * 60)
        )
        ProgressRow(
            title: "Kritisch (rot)",
            utilizationPercent: 97,
            resetsAt: Date().addingTimeInterval(120)
        )
    }
    .padding()
    .frame(width: 320)
}
