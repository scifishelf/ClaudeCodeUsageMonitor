import SwiftUI

struct PopoverView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            rows
            Divider()
            footer
        }
        .frame(width: 320)
        .padding(.vertical, 8)
    }

    private var header: some View {
        HStack {
            Text("Claude Code Usage")
                .font(.headline)
            Spacer()
            Button {
                // Phase 4: refreshNow()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .disabled(true)
            .help("Aktualisieren (Phase 4)")

            Button {
                // Phase 7: Settings
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .disabled(true)
            .help("Einstellungen (Phase 7)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 14) {
            dummyRow(title: "5-Stunden-Session", percent: 0.06, reset: "Reset in 4h 23min")
            dummyRow(title: "Wochenlimit (alle Modelle)", percent: 0.35, reset: "Reset in 2d 8h")
            dummyRow(title: "Wochenlimit (Opus)", percent: 0.0, reset: "Kein aktiver Zeitraum")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func dummyRow(title: String, percent: Double, reset: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.subheadline)
                Spacer()
                Text("\(Int(percent * 100))%")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: percent)
                .progressViewStyle(.linear)
            Text(reset)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        HStack {
            Text("Zuletzt aktualisiert: vor —")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Beenden") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }
}

#Preview {
    PopoverView()
}
