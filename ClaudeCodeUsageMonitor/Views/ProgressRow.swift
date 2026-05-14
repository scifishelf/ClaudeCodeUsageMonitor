import SwiftUI

struct ProgressRow: View {
    let title: String
    let utilizationPercent: Double
    let resetsAt: Date?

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
            ProgressView(value: clampedValue)
                .progressViewStyle(.linear)
                .tint(UsageColor.color(for: utilizationPercent))
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text(UsageFormatting.resetCountdown(to: resetsAt, now: ctx.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private var clampedValue: Double {
        min(max(utilizationPercent / 100.0, 0), 1)
    }

    private var percentLabel: String {
        "\(Int(utilizationPercent.rounded()))%"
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
            utilizationPercent: 35,
            resetsAt: Date().addingTimeInterval(2 * 86400 + 8 * 3600)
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
