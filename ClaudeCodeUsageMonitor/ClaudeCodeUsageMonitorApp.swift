import SwiftUI

@main
struct ClaudeCodeUsageMonitorApp: App {
    @State private var viewModel = UsageViewModel(
        api: UsageAPIService(),
        keychain: KeychainService()
    )

    var body: some Scene {
        MenuBarExtra {
            PopoverView(viewModel: viewModel)
        } label: {
            MenuBarLabel(viewModel: viewModel)
        }
        .menuBarExtraStyle(.window)
    }
}
