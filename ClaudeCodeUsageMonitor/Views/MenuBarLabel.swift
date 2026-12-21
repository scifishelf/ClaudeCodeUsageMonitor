import SwiftUI

struct MenuBarLabel: View {
    let store: AccountsStore

    @AppStorage("showOpus") private var showOpus: Bool = true
    @AppStorage(MenuBarFormatting.showCodexKey) private var showCodex: Bool = true
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        // Als Bild gerendert: Die Menüleiste übernimmt nur ein Image und einen Text
        // und färbt Symbole als Template ein. So bleiben die Farbpunkte erhalten und
        // jeder Account bekommt sein eigenes Segment.
        Image(nsImage: renderedLabel)
            .accessibilityLabel(accessibilityText)
            .task { store.start() }
    }

    private var renderedLabel: NSImage {
        let renderer = ImageRenderer(content: labelContent)
        renderer.scale = displayScale
        let image = renderer.nsImage ?? NSImage()
        image.isTemplate = false
        return image
    }

    private var labelContent: some View {
        HStack(spacing: 10) {
            // Vor `start()` ist `monitors` leer. Ohne Inhalt hätte das Label
            // Breite 0, würde nie erscheinen und `.task` nie auslösen.
            if store.monitors.isEmpty {
                dot(.secondary)
            }
            ForEach(store.monitors) { monitor in
                HStack(spacing: 4) {
                    let vm = monitor.viewModel
                    dot(MenuBarFormatting.dotColor(limits: vm.limits, state: vm.state, showOpus: showOpus))
                    Text(segmentText(for: monitor))
                }
            }
            if let codex = visibleCodex {
                HStack(spacing: 4) {
                    dot(MenuBarFormatting.codexDotColor(codex))
                    Text(MenuBarFormatting.codexSegment(codex))
                }
            }
        }
        .font(.system(size: 13).monospacedDigit())
        .foregroundStyle(colorScheme == .dark ? Color.white : Color.black)
        .environment(\.colorScheme, colorScheme)
    }

    private func dot(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
    }

    private func segmentText(for monitor: AccountMonitor) -> String {
        let values = MenuBarFormatting.percentString(limits: monitor.viewModel.limits, showOpus: showOpus)
        return store.monitors.count > 1 ? "\(monitor.account.shortName) \(values)" : values
    }

    /// Werte zum Zeitpunkt des Renderns. Ein Fensterreset ohne neuen Codex-Turn
    /// erscheint spätestens mit dem nächsten Refresh-Takt.
    private var visibleCodex: CodexUsage? {
        guard showCodex else { return nil }
        return store.codex.usage?.current(at: Date())
    }

    private var accessibilityText: String {
        var parts = store.monitors.map(segmentText(for:))
        if let codex = visibleCodex { parts.append(MenuBarFormatting.codexSegment(codex)) }
        return parts.joined(separator: ", ")
    }
}

/// Reine Formatierungslogik der Menüleiste (testbar ohne View).
enum MenuBarFormatting {
    static let showCodexKey = "showCodexInMenuBar"

    /// `CX 3%` bzw. `CX 12% · 21%` (5 Stunden, Woche).
    static func codexSegment(_ usage: CodexUsage) -> String {
        "CX " + usage.windows.map { format($0.usedPercent) }.joined(separator: " · ")
    }

    static func codexDotColor(_ usage: CodexUsage) -> Color {
        UsageColor.color(for: usage.windows.map(\.usedPercent).max() ?? 0)
    }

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

    /// Punkt-Farbe = höchster der angezeigten Werte (PRD §4.1), einschließlich
    /// der Modell-Limits aus dem Wochenbalken.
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
        // Modell-Limits (z. B. Fable) zählen mit: Ist das Kontingent fast leer,
        // soll der Punkt warnen, auch wenn das Gesamtlimit noch Luft hat.
        values.append(contentsOf: limits.weeklyShares.map(\.limitUtilization))
        return UsageColor.color(for: values.max() ?? 0)
    }

    private static func opusVisible(in limits: UsageLimits, showOpus: Bool) -> Bool {
        showOpus && limits.sevenDayOpus?.resetsAt != nil
    }

    private static func format(_ percent: Double) -> String {
        "\(Int(percent.rounded()))%"
    }
}
