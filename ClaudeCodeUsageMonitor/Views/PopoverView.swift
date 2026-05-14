import SwiftUI

struct PopoverView: View {
    let viewModel: UsageViewModel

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
                // Phase 7: Settings-Sheet
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .disabled(true)
            .help("Einstellungen (folgt in Phase 7)")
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
                ErrorPlaceholder(kind: kind) {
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
            ProgressRow(
                title: "Wochenlimit (Opus)",
                utilizationPercent: limits.sevenDayOpus.utilization,
                resetsAt: limits.sevenDayOpus.resetsAt
            )

            if case .error(let kind) = viewModel.state {
                ErrorBanner(kind: kind)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(alignment: .firstTextBaseline) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text("Zuletzt aktualisiert: \(UsageFormatting.lastUpdatedRelative(viewModel.lastUpdated, now: ctx.date))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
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
}

// MARK: - Placeholder Subviews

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

private struct ErrorPlaceholder: View {
    let kind: UsageErrorKind
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .imageScale(.large)
                Text(usageErrorMessage(for: kind))
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Erneut versuchen", action: retry)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
    }
}

private struct ErrorBanner: View {
    let kind: UsageErrorKind

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.orange)
            Text(usageErrorMessage(for: kind))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Phase-5-Minimal-Mapping. Phase 6 baut die spezifischen Cases (Schlüsselbund-Button,
/// "offline"-Footer, exakte Retry-Countdowns) explizit aus.
private func usageErrorMessage(for kind: UsageErrorKind) -> String {
    switch kind {
    case .keychainNotFound:
        return "Claude Code-Credentials nicht gefunden. Bitte Claude Code starten und einloggen."
    case .keychainAccessDenied:
        return "Keychain-Zugriff verweigert. Bitte in der Schlüsselbundverwaltung erlauben."
    case .keychainMalformed(let m):
        return "Keychain-Eintrag konnte nicht gelesen werden: \(m)"
    case .keychainOSStatus(let s):
        return "Keychain-Fehler (Status \(s))."
    case .unauthorized:
        return "Token abgelaufen. Bitte Claude Code im Terminal starten — danach erneut versuchen."
    case .forbidden:
        return "Zugriff verweigert (403)."
    case .rateLimited(let retry):
        if let retry { return "API-Rate-Limit. Nächster Versuch in ca. \(Int(retry))s." }
        return "API-Rate-Limit aktiv — Backoff läuft."
    case .server(let s):
        return "Server-Fehler (\(s)) — neuer Versuch im Backoff."
    case .unexpectedStatus(let s):
        return "Unerwarteter HTTP-Status \(s)."
    case .decoding(let m):
        return "Antwort konnte nicht gelesen werden: \(m)"
    case .network(let m):
        return "Netzwerkfehler: \(m)"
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
