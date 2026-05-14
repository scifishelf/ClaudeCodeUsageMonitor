import SwiftUI

struct PopoverView: View {
    let viewModel: UsageViewModel

    @AppStorage("showOpus") private var showOpus: Bool = true
    @State private var showingSettings: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            content
            Divider()
            footer
        }
        .frame(width: 320)
        .padding(.vertical, 8)
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text("Claude Code Usage")
                .font(.headline)
            Spacer()
            Button {
                Task { await viewModel.refreshNow() }
            } label: {
                if isLoading {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .buttonStyle(.borderless)
            .disabled(isLoading)
            .help("Jetzt aktualisieren")

            Button {
                showingSettings = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Einstellungen")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    // MARK: - Content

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
                title: "5-Stunden-Session",
                utilizationPercent: limits.fiveHour.utilization,
                resetsAt: limits.fiveHour.resetsAt
            )
            ProgressRow(
                title: "Wochenlimit (alle Modelle)",
                utilizationPercent: limits.sevenDay.utilization,
                resetsAt: limits.sevenDay.resetsAt
            )
            if showOpus {
                ProgressRow(
                    title: "Wochenlimit (Opus)",
                    utilizationPercent: limits.sevenDayOpus.utilization,
                    resetsAt: limits.sevenDayOpus.resetsAt
                )
            }

            if case .error(let kind) = viewModel.state {
                ErrorBanner(kind: kind, nextRetryAt: viewModel.nextRetryAt)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text("Zuletzt aktualisiert: \(UsageFormatting.lastUpdatedRelative(viewModel.lastUpdated, now: ctx.date))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if showOfflineBadge {
                OfflineBadge()
            }
            Spacer()
            Button("Beenden") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    // MARK: - Helpers

    private var isLoading: Bool {
        if case .loading = viewModel.state { return true }
        return false
    }

    /// Offline-Indikator: nur wenn ein last-good-Wert existiert UND der aktuelle Fehler
    /// netzbezogen ist (`.network`). Bei `.rateLimited`/`.server` etc. ist die Verbindung
    /// intakt — das fällt nicht unter „offline" laut PRD §5.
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
            Text("Lade Usage-Daten…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 18)
    }
}

#Preview("Loaded") {
    let api = PreviewAPI()
    let keychain = PreviewKeychain()
    let vm = UsageViewModel(api: api, keychain: keychain)
    return PopoverView(viewModel: vm)
        .task { await vm.refreshNow() }
}

#Preview("Loading") {
    PopoverView(viewModel: UsageViewModel(api: NeverAPI(), keychain: PreviewKeychain()))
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
