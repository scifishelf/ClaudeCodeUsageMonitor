import SwiftUI
import ServiceManagement

/// Einstellungen-Sheet (PRD §4.3).
/// Minimal, weil der MVP genau zwei Toggles + Info + Versionsanzeige hat.
struct SettingsView: View {
    @AppStorage("showOpus") private var showOpus: Bool = true
    @State private var launchAtLoginEnabled: Bool = false
    @State private var launchAtLoginError: String? = nil
    @Environment(\.dismiss) private var dismiss

    private static let infoText = "Diese App liest Usage-Daten aus dem inoffiziellen Claude-Code-API-Endpoint. Der Endpoint ist nicht dokumentiert und kann sich jederzeit ändern."

    /// Platzhalter — beim Veröffentlichen auf das tatsächliche Repository setzen.
    private static let repoURL = URL(string: "https://github.com/ansgarsimon/ClaudeCodeUsageMonitor")!

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            VStack(alignment: .leading, spacing: 10) {
                Toggle("Bei Login starten", isOn: $launchAtLoginEnabled)
                    .onChange(of: launchAtLoginEnabled) { _, newValue in
                        applyLaunchAtLogin(newValue)
                    }

                if let err = launchAtLoginError {
                    Label(err, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Toggle("Opus-Wochenlimit anzeigen", isOn: $showOpus)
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
            Text("Einstellungen")
                .font(.title3.weight(.semibold))
            Spacer()
            Button("Fertig") { dismiss() }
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
            launchAtLoginError = "Login-Item konnte nicht \(enable ? "aktiviert" : "deaktiviert") werden: \(error.localizedDescription)"
            launchAtLoginEnabled = !enable
        }
    }
}

#Preview {
    SettingsView()
}
