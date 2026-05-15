import SwiftUI

struct PopoverView: View {
    let viewModel: UsageViewModel

    @AppStorage("showOpus") private var showOpus: Bool = true
    @State private var showingSettings: Bool = false
    @State private var showingDonate: Bool = false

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
        .sheet(isPresented: $showingDonate) {
            DonateView()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text("Claude Code Usage")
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
                title: "5-Hour Session",
                utilizationPercent: limits.fiveHour.utilization,
                resetsAt: limits.fiveHour.resetsAt
            )
            ProgressRow(
                title: "Weekly Limit (All Models)",
                utilizationPercent: limits.sevenDay.utilization,
                resetsAt: limits.sevenDay.resetsAt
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

    // MARK: - Footer

    private var footer: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text("Last updated: \(UsageFormatting.lastUpdatedRelative(viewModel.lastUpdated, now: ctx.date))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if showOfflineBadge {
                OfflineBadge()
            }
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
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
            Text("Loading usage data…")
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
