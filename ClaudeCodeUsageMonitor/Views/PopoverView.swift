import SwiftUI

struct PopoverView: View {
    let store: AccountsStore

    @State private var showingSettings: Bool = false
    @State private var showingDonate: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            ForEach(Array(store.monitors.enumerated()), id: \.element.id) { index, monitor in
                if index > 0 {
                    Divider().padding(.horizontal, 14)
                }
                AccountSection(
                    monitor: monitor,
                    showsAccountHeader: showsSectionHeaders
                )
            }
            if let codex = store.codex.usage {
                Divider().padding(.horizontal, 14)
                CodexSection(usage: codex)
            }
            Divider()
            footer
        }
        .frame(width: 320)
        .padding(.vertical, 8)
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showingDonate) {
            DonateView()
        }
    }

    /// Kopfzeilen braucht es, sobald mehr als ein Kontingent im Popover steht.
    private var showsSectionHeaders: Bool {
        store.monitors.count > 1 || store.codex.usage != nil
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            // Mit Codex daneben trägt „Claude Code" nicht mehr für das ganze Popover.
            Text(store.codex.usage == nil ? "Claude Code Usage" : "AI Usage")
                .font(.headline)
            Spacer()
            Button {
                showingDonate = true
            } label: {
                Image(systemName: "gift")
            }
            .buttonStyle(.borderless)
            .help("Support this project")

            Button {
                Task { await store.refreshAll() }
            } label: {
                if store.isAnyLoading {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .buttonStyle(.borderless)
            .disabled(store.isAnyLoading)
            .help("Refresh now")

            Button {
                showingSettings = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Settings")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            // Ohne Abschnittsköpfe im Footer, sonst je Abschnitt.
            if !showsSectionHeaders, let vm = store.monitors.first?.viewModel {
                LastUpdatedLabel(viewModel: vm, prefix: "Last updated: ")
            }
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }
}

// MARK: - Account Section

/// Inhalt eines Accounts: optional Kopfzeile (Org-Name, Kürzel, Stand), dann
/// Fortschrittsbalken, Fehlerkarte oder Ladezustand.
private struct AccountSection: View {
    let monitor: AccountMonitor
    let showsAccountHeader: Bool

    @AppStorage("showOpus") private var showOpus: Bool = true

    private var viewModel: UsageViewModel { monitor.viewModel }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsAccountHeader {
                accountHeader
            }
            content
        }
    }

    private var accountHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            SectionBadge(text: monitor.account.shortName)
            Text(monitor.account.displayName)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 6)
            LastUpdatedLabel(viewModel: viewModel, prefix: "")
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
    }

    @ViewBuilder
    private var content: some View {
        if let limits = viewModel.limits {
            rows(for: limits)
        } else {
            switch viewModel.state {
            case .error(let kind):
                ErrorCard(kind: kind, nextRetryAt: viewModel.nextRetryAt) {
                    Task { await viewModel.refreshNow() }
                }
            default:
                LoadingPlaceholder()
            }
        }
    }

    private func rows(for limits: UsageLimits) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ProgressRow(
                title: "5-Hour Session",
                utilizationPercent: limits.fiveHour.utilization,
                resetsAt: limits.fiveHour.resetsAt
            )
            ProgressRow(
                title: "Weekly Limit (All Models)",
                utilizationPercent: limits.sevenDay.utilization,
                resetsAt: limits.sevenDay.resetsAt,
                shares: limits.weeklyShares
            )
            if showOpus, let opus = limits.sevenDayOpus {
                ProgressRow(
                    title: "Weekly Limit (Opus)",
                    utilizationPercent: opus.utilization,
                    resetsAt: opus.resetsAt
                )
            }

            if case .error(let kind) = viewModel.state {
                ErrorBanner(kind: kind, nextRetryAt: viewModel.nextRetryAt)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

// MARK: - Codex Section

/// Codex-Kontingent aus den lokalen Session-Logs. Statt „zuletzt abgefragt"
/// steht rechts, wann Codex die Werte geschrieben hat (letzter Turn).
private struct CodexSection: View {
    let usage: CodexUsage

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            rows
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            SectionBadge(text: "CX")
            Text("Codex")
                .font(.subheadline.weight(.semibold))
            if let plan = usage.planDisplayName {
                Text(plan)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 6)
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text("last turn " + UsageFormatting.lastUpdatedRelative(usage.observedAt, now: ctx.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .help("Codex writes its limits to the local session log after each turn.")
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
    }

    private var rows: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(usage.current(at: ctx.date).windows.enumerated()), id: \.offset) { _, window in
                    ProgressRow(
                        title: window.title,
                        utilizationPercent: window.usedPercent,
                        resetsAt: window.resetsAt
                    )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }
}

/// Kürzel-Plakette vor dem Namen eines Kontingents (`DEV`, `CX`).
private struct SectionBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold).monospaced())
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.secondary.opacity(0.15))
            )
    }
}

// MARK: - Last Updated

/// Relative Aktualisierungszeit plus Offline-Badge, wenn ein last-good-Wert
/// existiert UND der aktuelle Fehler netzbezogen ist (`.network`). Bei
/// `.rateLimited`/`.server` etc. ist die Verbindung intakt, das fällt nicht
/// unter „offline" laut PRD §5.
private struct LastUpdatedLabel: View {
    let viewModel: UsageViewModel
    let prefix: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text(prefix + UsageFormatting.lastUpdatedRelative(viewModel.lastUpdated, now: ctx.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if showOfflineBadge {
                OfflineBadge()
            }
        }
    }

    private var showOfflineBadge: Bool {
        guard viewModel.limits != nil else { return false }
        if case .error(.network) = viewModel.state { return true }
        return false
    }
}

// MARK: - Placeholder Subview

private struct LoadingPlaceholder: View {
    var body: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text("Loading usage data…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 18)
    }
}

#Preview("Two accounts") {
    let store = AccountsStore(
        discover: {
            [
                ClaudeAccount(keychainService: "a", configDir: nil, organizationName: "Acme Development GmbH", shortName: "DEV"),
                ClaudeAccount(keychainService: "b", configDir: "/tmp/.claude-solutions", organizationName: "Acme Solutions GmbH", shortName: "SOL")
            ]
        },
        makeViewModel: { _ in UsageViewModel(api: PreviewAPI(), keychain: PreviewKeychain()) }
    )
    return PopoverView(store: store)
        .task { store.start(); await store.refreshAll() }
}

#Preview("Claude + Codex") {
    let store = AccountsStore(
        discover: {
            [ClaudeAccount(keychainService: "a", configDir: nil, organizationName: "Acme GmbH", shortName: "ACM")]
        },
        makeViewModel: { _ in UsageViewModel(api: PreviewAPI(), keychain: PreviewKeychain()) },
        codex: CodexMonitor(read: {
            CodexUsage(
                windows: [
                    .init(usedPercent: 12, windowMinutes: 300, resetsAt: Date().addingTimeInterval(3 * 3600)),
                    .init(usedPercent: 21, windowMinutes: 10080, resetsAt: Date().addingTimeInterval(4 * 86400))
                ],
                planType: "team",
                observedAt: Date().addingTimeInterval(-25 * 60)
            )
        })
    )
    return PopoverView(store: store)
        .task { store.start(); await store.refreshAll() }
}

#Preview("Loading") {
    let store = AccountsStore(
        discover: {
            [ClaudeAccount(keychainService: "a", configDir: nil, organizationName: nil, shortName: "CC")]
        },
        makeViewModel: { _ in UsageViewModel(api: NeverAPI(), keychain: PreviewKeychain()) }
    )
    return PopoverView(store: store)
        .task { store.start() }
}
private struct PreviewAPI: UsageAPIServicing {
    func fetchUsageLimits(token: String) async throws -> UsageLimits {
        UsageLimits(
            fiveHour: .init(utilization: 6, resetsAt: Date().addingTimeInterval(4 * 3600 + 23 * 60)),
            sevenDay: .init(utilization: 35, resetsAt: Date().addingTimeInterval(2 * 86400 + 8 * 3600)),
            sevenDayOpus: .init(utilization: 0, resetsAt: nil)
        )
    }
}

private struct NeverAPI: UsageAPIServicing {
    func fetchUsageLimits(token: String) async throws -> UsageLimits {
        try await Task.sleep(nanoseconds: .max)
        throw UsageAPIError.network(message: "never")
    }
}

private struct PreviewKeychain: KeychainReading {
    func readAccessToken() throws -> String { "preview-token" }
}
