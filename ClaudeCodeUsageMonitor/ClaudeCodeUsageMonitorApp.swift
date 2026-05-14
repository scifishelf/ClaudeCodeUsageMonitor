import SwiftUI

@main
struct ClaudeCodeUsageMonitorApp: App {
    var body: some Scene {
        MenuBarExtra {
            VStack(alignment: .leading, spacing: 8) {
                Text("Claude Code Usage")
                    .font(.headline)
                Text("Skeleton — Phase 0")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Divider()
                Button("Quit") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .padding(12)
            .frame(width: 240)
        } label: {
            Text("●  --% · --% · --%")
                .font(.system(.body, design: .monospaced))
        }
        .menuBarExtraStyle(.window)
    }
}
