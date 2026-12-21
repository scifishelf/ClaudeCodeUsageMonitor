import SwiftUI
import ServiceManagement

/// Einstellungen-Sheet (PRD §4.3).
/// Minimal: drei Toggles + Info + Versionsanzeige.
struct SettingsView: View {
    @AppStorage("showOpus") private var showOpus: Bool = true
    @AppStorage(MenuBarFormatting.showCodexKey) private var showCodex: Bool = true
    @AppStorage(AppDelegate.showInDockKey) private var showInDock: Bool = false
    @State private var launchAtLoginEnabled: Bool = false
    @State private var launchAtLoginError: String? = nil
    @Environment(\.dismiss) private var dismiss

    private static let infoText = "This app reads usage data from an unofficial Claude Code API endpoint. The endpoint is undocumented and may change at any time. Codex limits are read from the local Codex session logs and are as current as the last Codex turn."

    private static let repoURL = URL(string: "https://github.com/scifishelf/ClaudeCodeUsageMonitor")!

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            VStack(alignment: .leading, spacing: 10) {
                Toggle("Launch at Login", isOn: $launchAtLoginEnabled)
                    .onChange(of: launchAtLoginEnabled) { _, newValue in
                        applyLaunchAtLogin(newValue)
                    }

                if let err = launchAtLoginError {
                    Label(err, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Toggle("Show Opus weekly limit", isOn: $showOpus)

                Toggle("Show Codex in menu bar", isOn: $showCodex)

                Toggle("Show in Dock", isOn: $showInDock)
                    .onChange(of: showInDock) { _, newValue in
                        AppDelegate.applyDockVisibility(newValue)
                    }
            }

            Divider()

            Text(Self.infoText)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Text("Version \(versionString)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Spacer()
                Link("GitHub", destination: Self.repoURL)
                    .font(.caption)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onAppear { syncLaunchAtLoginState() }
    }

    private var header: some View {
        HStack {
            Text("Settings")
                .font(.title3.weight(.semibold))
            Spacer()
            Button("Done") { dismiss() }
                .keyboardShortcut(.defaultAction)
        }
    }

    private var versionString: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    private func syncLaunchAtLoginState() {
        launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
    }

    /// Spiegel das `launchAtLoginEnabled`-Flag auf das tatsächliche LoginItem-Register.
    /// Bei Fehler wird der Toggle zurückgesetzt und eine Hinweis-Zeile eingeblendet,
    /// damit kein inkonsistenter Zustand zwischen UI und `SMAppService` entsteht.
    private func applyLaunchAtLogin(_ enable: Bool) {
        do {
            if enable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = "Failed to \(enable ? "enable" : "disable") login item: \(error.localizedDescription)"
            launchAtLoginEnabled = !enable
        }
    }
}

#Preview {
    SettingsView()
}
