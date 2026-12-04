import SwiftUI

struct MenuBarLabel: View {
    let store: AccountsStore

    @AppStorage("showOpus") private var showOpus: Bool = true

    var body: some View {
        // Ein einziger zusammengesetzter `Text`: Das `MenuBarExtra`-Label übernimmt
        // nur ein Image und einen Text, weitere Views in einem HStack fallen weg.
        label
            .font(.system(.body, design: .monospaced))
            .monospacedDigit()
            .task { store.start() }
    }

    private var label: Text {
        // Vor `start()` ist `monitors` leer. Ohne Inhalt hätte das Label
        // Breite 0, würde nie erscheinen und `.task` nie auslösen.
        guard !store.monitors.isEmpty else {
            return dot(.secondary)
        }
        return store.monitors.enumerated().reduce(Text("")) { result, item in
            let (index, monitor) = item
            let separator = index > 0 ? Text("   ") : Text("")
            return result + separator + segment(for: monitor)
        }
    }

    /// Ein Account: Farbpunkt, bei mehreren Accounts das Kürzel, dann die Werte.
    private func segment(for monitor: AccountMonitor) -> Text {
        let vm = monitor.viewModel
        let color = MenuBarFormatting.dotColor(limits: vm.limits, state: vm.state, showOpus: showOpus)
        return dot(color) + Text(" " + segmentText(for: monitor))
    }

    private func dot(_ color: Color) -> Text {
        Text(Image(systemName: "circle.fill"))
            .font(.system(size: 9))
            .foregroundColor(color)
    }

    private func segmentText(for monitor: AccountMonitor) -> String {
        let values = MenuBarFormatting.percentString(limits: monitor.viewModel.limits, showOpus: showOpus)
        return store.monitors.count > 1 ? "\(monitor.account.shortName) \(values)" : values
    }
}

/// Reine Formatierungslogik der Menüleiste (testbar ohne View).
enum MenuBarFormatting {
    static func percentString(limits: UsageLimits?, showOpus: Bool) -> String {
        guard let limits else {
            return showOpus ? "--% · --% · --%" : "--% · --%"
        }
        let five = format(limits.fiveHour.utilization)
        let seven = format(limits.sevenDay.utilization)
        if !opusVisible(in: limits, showOpus: showOpus) {
            return "\(five) · \(seven)"
        }
        let opus = format(limits.sevenDayOpus?.utilization ?? 0)
        return "\(five) · \(seven) · \(opus)"
    }

    /// Punkt-Farbe = höchster der angezeigten Werte (PRD §4.1).
    /// Solange noch nichts geladen wurde → grau. Bei Fehler ohne Last-Good → orange.
    static func dotColor(limits: UsageLimits?, state: UsageLoadState, showOpus: Bool) -> Color {
        guard let limits else {
            if case .error = state { return .orange }
            return .secondary
        }
        var values = [limits.fiveHour.utilization, limits.sevenDay.utilization]
        // Opus zählt nur, wenn er auch angezeigt wird (Toggle an UND `resets_at != nil`),
        // sonst stört ein „leerer" 0%-Opus die Farbcodierung nicht.
        if opusVisible(in: limits, showOpus: showOpus) {
            values.append(limits.sevenDayOpus?.utilization ?? 0)
        }
        return UsageColor.color(for: values.max() ?? 0)
    }

    private static func opusVisible(in limits: UsageLimits, showOpus: Bool) -> Bool {
        showOpus && limits.sevenDayOpus?.resetsAt != nil
    }

    private static func format(_ percent: Double) -> String {
        "\(Int(percent.rounded()))%"
    }
}
