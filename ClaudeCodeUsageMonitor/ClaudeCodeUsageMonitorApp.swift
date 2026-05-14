import SwiftUI

@main
struct ClaudeCodeUsageMonitorApp: App {
    var body: some Scene {
        MenuBarExtra {
            PopoverView()
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)
    }
}
