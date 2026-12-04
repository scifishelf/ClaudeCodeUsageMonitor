import SwiftUI

@main
struct ClaudeCodeUsageMonitorApp: App {
    @State private var store = AccountsStore.live()

    var body: some Scene {
        MenuBarExtra {
            PopoverView(store: store)
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)
    }
}
