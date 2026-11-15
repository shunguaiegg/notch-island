import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController {

    private let settings: AppSettings
    private let launchAtLogin = LaunchAtLoginManager()
    private var window: NSWindow?

    init(settings: AppSettings) {
        self.settings = settings
    }

    func show() {
        launchAtLogin.refresh()
        if window == nil {
            makeWindow()
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() {
        let hosting = NSHostingController(
            rootView: SettingsView(settings: settings, launchAtLogin: launchAtLogin)
        )
        let window = NSWindow(contentViewController: hosting)
        window.title = "灵动岛设置"
        window.styleMask = [.titled, .closable]
        window.setContentSize(NSSize(width: 430, height: 660))
        window.isReleasedWhenClosed = false
        window.center()
        window.titlebarAppearsTransparent = false
        window.appearance = NSAppearance(named: .darkAqua)
        self.window = window
    }
}
