import AppKit
import SwiftUI

/// Optionales Dock-Symbol (Einstellung „Show in Dock").
///
/// Die App bleibt per `LSUIElement` eine Menüleisten-App. Ist die Einstellung
/// aktiv, wechselt sie zur Laufzeit auf `.regular` und bekommt damit ein
/// Dock-Symbol. Ein Klick darauf öffnet dieselbe Ansicht wie das Popover in
/// einem Fenster. Beim Start öffnet sich bewusst kein Fenster, damit
/// „Launch at Login" still bleibt.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static let showInDockKey = "showInDock"

    let store = AccountsStore.live()
    private var window: NSWindow?

    static func applyDockVisibility(_ visible: Bool) {
        NSApp.setActivationPolicy(visible ? .regular : .accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.applyDockVisibility(UserDefaults.standard.bool(forKey: Self.showInDockKey))
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return false
    }

    private func showWindow() {
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let host = NSHostingController(rootView: PopoverView(store: store))
        // Fensterhöhe folgt dem Inhalt (1 oder mehrere Accounts, Fehlerkarte).
        host.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.title = "Claude Code Usage"
        // Der Titel steht schon in der Kopfzeile der Ansicht.
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
