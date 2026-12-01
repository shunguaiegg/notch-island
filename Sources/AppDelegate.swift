import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {

    private let settings = AppSettings()
    private var controller: IslandController?
    private var statusItem: NSStatusItem?
    private var settingsWindow: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let settingsWindow = SettingsWindowController(settings: settings)
        self.settingsWindow = settingsWindow

        ensureController()
        setupStatusItem()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    /// 按需创建灵动岛控制器；暂时没有屏幕时保持 nil，等屏幕恢复后再补建。
    private func ensureController() {
        guard controller == nil else { return }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }

        let controller = IslandController(settings: settings, screen: screen)
        self.controller = controller
        controller.onOpenSettings = { [weak self] in
            self?.settingsWindow?.show()
        }
        controller.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.stop()
        controller?.monitor.stop()
        controller?.nowPlaying.stop()
        controller?.bluetooth.stop()
        controller?.power.stop()
        controller?.network.stop()
    }

    @objc private func screenParametersChanged(_ notification: Notification) {
        if controller == nil {
            ensureController()
        } else {
            controller?.refreshScreens()
        }
    }

    // MARK: - Status item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "灵动岛")
                ?? NSImage(systemSymbolName: "cpu", accessibilityDescription: "灵动岛")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "灵动岛 · CPU / 内存 / 音乐"
        }

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let controller else { return }
        let monitor = controller.monitor

        menu.removeAllItems()

        let header = NSMenuItem(title: "灵动岛", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        let stats = NSMenuItem(
            title: String(
                format: "CPU %.0f%%    ·    内存 %.0f%%",
                monitor.cpuUsage * 100,
                monitor.memoryUsage * 100
            ),
            action: nil,
            keyEquivalent: ""
        )
        stats.isEnabled = false
        menu.addItem(stats)
        menu.addItem(.separator())

        let visibility = NSMenuItem(
            title: controller.isVisible ? "隐藏灵动岛" : "显示灵动岛",
            action: #selector(toggleVisibility),
            keyEquivalent: ""
        )
        visibility.target = self
        menu.addItem(visibility)

        let styleItem = NSMenuItem(title: "锁定样式", action: nil, keyEquivalent: "")
        styleItem.submenu = makeStyleMenu()
        menu.addItem(styleItem)

        let settingsItem = NSMenuItem(
            title: "设置…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let refresh = NSMenuItem(title: "刷新频率", action: nil, keyEquivalent: "")
        refresh.submenu = makeRefreshMenu(current: monitor.updateInterval)
        menu.addItem(refresh)

        let move = NSMenuItem(
            title: "移动到鼠标所在屏幕",
            action: #selector(moveToMouseScreen),
            keyEquivalent: ""
        )
        move.target = self
        menu.addItem(move)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "退出灵动岛", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private func makeStyleMenu() -> NSMenu {
        let menu = NSMenu()
        guard let settings = controller?.settings else { return menu }

        for style in DisplayStyle.allCases {
            let item = NSMenuItem(
                title: style.menuTitle,
                action: #selector(changeStyle(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = style.rawValue
            item.state = settings.styleMode == style ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    private func makeRefreshMenu(current: TimeInterval) -> NSMenu {
        let menu = NSMenu()
        let intervals: [TimeInterval] = [0.5, 1.0, 2.0, 5.0]
        for interval in intervals {
            let item = NSMenuItem(
                title: interval == 0.5 ? "0.5 秒" : "\(Int(interval)) 秒",
                action: #selector(changeRefreshInterval(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = NSNumber(value: interval)
            item.state = abs(current - interval) < 0.001 ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    // MARK: - Actions

    @objc private func toggleVisibility() {
        controller?.toggleVisibility()
    }

    @objc private func changeStyle(_ sender: NSMenuItem) {
        guard
            let raw = sender.representedObject as? String,
            let style = DisplayStyle(rawValue: raw)
        else { return }
        controller?.settings.styleMode = style
    }

    @objc private func changeRefreshInterval(_ sender: NSMenuItem) {
        guard let interval = (sender.representedObject as? NSNumber)?.doubleValue else { return }
        controller?.settings.refreshInterval = interval
    }

    @objc private func openSettings() {
        settingsWindow?.show()
    }

    @objc private func moveToMouseScreen() {
        controller?.moveToScreenUnderMouse()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
