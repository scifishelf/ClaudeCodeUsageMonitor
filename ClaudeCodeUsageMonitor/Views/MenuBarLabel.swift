import SwiftUI

struct MenuBarLabel: View {
    let viewModel: UsageViewModel

    @AppStorage("showOpus") private var showOpus: Bool = true

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "circle.fill")
                .foregroundStyle(dotColor)
                .font(.system(size: 9))
            Text(percentString)
                .font(.system(.body, design: .monospaced))
                .monospacedDigit()
        }
        .task { viewModel.start() }
    }

    /// Punkt-Farbe = höchster der angezeigten Werte (PRD §4.1).
    /// Solange noch nichts geladen wurde → graut aus. Bei Fehler ohne Last-Good → orange.
    private var dotColor: Color {
        guard let limits = viewModel.limits else {
            if case .error = viewModel.state { return .orange }
            return .secondary
        }
        let utilizations = relevantUtilizations(in: limits)
        let maxUtil = utilizations.max() ?? 0
        return UsageColor.color(for: maxUtil)
    }

    private var percentString: String {
        guard let limits = viewModel.limits else {
            return showOpus ? "--% · --% · --%" : "--% · --%"
        }
        let five = format(limits.fiveHour.utilization)
        let seven = format(limits.sevenDay.utilization)
        if !opusVisible(in: limits) {
            return "\(five) · \(seven)"
        }
        let opus = format(limits.sevenDayOpus?.utilization ?? 0)
        return "\(five) · \(seven) · \(opus)"
    }

    /// Opus wird beim Max-Vergleich nur berücksichtigt, wenn er auch angezeigt wird
    /// (Toggle an UND `resets_at != nil`) — sonst stört ein „leerer" 0%-Opus die
    /// Farbcodierung nicht.
    private func relevantUtilizations(in limits: UsageLimits) -> [Double] {
        var values = [limits.fiveHour.utilization, limits.sevenDay.utilization]
        if opusVisible(in: limits) {
            values.append(limits.sevenDayOpus?.utilization ?? 0)
        }
        return values
    }

    private func opusVisible(in limits: UsageLimits) -> Bool {
        showOpus && limits.sevenDayOpus?.resetsAt != nil
    }

    private func format(_ percent: Double) -> String {
        "\(Int(percent.rounded()))%"
    }
}

#Preview {
    MenuBarLabel(viewModel: UsageViewModel(api: PreviewLabelAPI(), keychain: PreviewLabelKeychain()))
        .padding()
}

private struct PreviewLabelAPI: UsageAPIServicing {
    func fetchUsageLimits(token: String) async throws -> UsageLimits {
        UsageLimits(
            fiveHour: .init(utilization: 6, resetsAt: nil),
            sevenDay: .init(utilization: 35, resetsAt: nil),
            sevenDayOpus: .init(utilization: 0, resetsAt: nil)
        )
    }
}

private struct PreviewLabelKeychain: KeychainReading {
    func readAccessToken() throws -> String { "preview-token" }
}
