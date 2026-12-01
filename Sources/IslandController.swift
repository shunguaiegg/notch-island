import AppKit
import Combine
import SwiftUI

@MainActor
final class IslandController {

    let settings: AppSettings
    let monitor: StatsMonitor
    let nowPlaying: NowPlayingService
    let bluetooth: BluetoothMonitor
    let power: PowerMonitor
    let network: NetworkMonitor
    let viewModel: IslandViewModel

    /// 由 AppDelegate 注入，用于打开设置窗口。
    var onOpenSettings: (() -> Void)?

    private let ui = WingUIState()
    private let panel: IslandPanel

    private var currentScreen: NSScreen
    private var currentScreenID: CGDirectDisplayID?
    private var geometry: IslandGeometry
    private var rightClickMonitor: Any?
    private var hoverTimer: Timer?
    private var contextMenuDepth = 0
    private var pendingRecompute = false
    private var isApplyingMode = false
    private var cancellables = Set<AnyCancellable>()

    private var collapseWorkItem: DispatchWorkItem?

    /// 屏幕由 AppDelegate 在确认存在后传入，避免无屏启动时崩溃。
    init(settings: AppSettings, screen: NSScreen) {
        currentScreen = screen
        currentScreenID = ScreenGeometry.screenID(screen)
        self.settings = settings
        geometry = IslandGeometry.current(for: screen)

        let monitor = StatsMonitor()
        self.monitor = monitor
        nowPlaying = NowPlayingService()
        bluetooth = BluetoothMonitor()
        power = PowerMonitor()
        network = NetworkMonitor()
        viewModel = IslandViewModel(monitor: monitor, ui: ui)
        viewModel.cameraGap = geometry.cameraGap
        viewModel.barHeight = geometry.barHeight

        let initial = IslandLayout.dimensions(
            mode: .system,
            expanded: false,
            cameraGap: geometry.cameraGap,
            barHeight: geometry.barHeight
        )
        let panel = IslandPanel(size: CGSize(width: initial.width, height: initial.height))
        self.panel = panel

        let hosting = IslandHostingView(
            rootView: UnifiedIslandView(
                model: viewModel,
                monitor: monitor,
                ui: ui,
                nowPlaying: nowPlaying
            )
        )
        hosting.frame = NSRect(origin: .zero, size: CGSize(width: initial.width, height: initial.height))
        hosting.autoresizingMask = [.width, .height]
        hosting.wantsLayer = true
        panel.contentView = hosting

        ui.onExpansionChanged = { [weak self] expanded in
            guard let self, !self.isApplyingMode else { return }
            if expanded {
                self.beginExpansion()
            } else {
                self.beginCollapse()
            }
        }

        bindServices()
        applySettings()
        observeSettings()

        rightClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { [weak self] event in
            guard let self, event.window === self.panel else { return event }
            // 菜单本身也会产生右键事件，避免嵌套弹出。
            guard self.contextMenuDepth == 0 else { return nil }

            // 只有点在当前可见的岛身范围内才弹菜单，窗口的透明边距不响应。
            let islandFrame = self.geometry.frame(mode: self.viewModel.mode, expanded: self.ui.isExpanded)
            guard islandFrame.contains(NSEvent.mouseLocation) else { return event }

            self.presentContextMenu()
            return nil
        }

        layout()
    }

    // MARK: - Bindings

    private func bindServices() {
        nowPlaying.$state
            .sink { [weak self] state in
                guard let self else { return }
                self.viewModel.nowPlaying = state
                self.recomputeMode()
            }
            .store(in: &cancellables)

        nowPlaying.$lyricText
            .sink { [weak self] text in
                self?.viewModel.lyricText = text
            }
            .store(in: &cancellables)

        bluetooth.$banner
            .sink { [weak self] banner in
                guard let self else { return }
                self.viewModel.bluetoothBanner = self.settings.bluetoothBannerEnabled ? banner : nil
                self.recomputeMode()
            }
            .store(in: &cancellables)

        power.$banner
            .sink { [weak self] banner in
                guard let self else { return }
                self.viewModel.powerBanner = banner
                self.recomputeMode()
            }
            .store(in: &cancellables)

        network.$banner
            .sink { [weak self] banner in
                guard let self else { return }
                self.viewModel.networkBanner = banner
                self.recomputeMode()
            }
            .store(in: &cancellables)
    }

    private func applySettings() {
        monitor.setUpdateInterval(settings.refreshInterval)
        nowPlaying.isLyricsEnabled = settings.lyricsEnabled
        // 蓝牙开关同时控制本地监测：关闭时不再枚举已配对设备。
        if settings.bluetoothBannerEnabled {
            bluetooth.start()
            viewModel.bluetoothBanner = bluetooth.banner
        } else {
            bluetooth.stop()
            viewModel.bluetoothBanner = nil
        }
    }

    private func observeSettings() {
        settings.$styleMode
            .sink { [weak self] _ in
                self?.recomputeMode()
            }
            .store(in: &cancellables)

        settings.$bluetoothBannerEnabled
            .sink { [weak self] enabled in
                guard let self else { return }
                if enabled {
                    self.bluetooth.start()
                    self.viewModel.bluetoothBanner = self.bluetooth.banner
                } else {
                    self.bluetooth.stop()
                    self.viewModel.bluetoothBanner = nil
                }
                self.recomputeMode()
            }
            .store(in: &cancellables)

        settings.$lyricsEnabled
            .sink { [weak self] enabled in
                guard let self else { return }
                self.nowPlaying.isLyricsEnabled = enabled
            }
            .store(in: &cancellables)

        settings.$refreshInterval
            .sink { [weak self] interval in
                self?.monitor.setUpdateInterval(interval)
            }
            .store(in: &cancellables)
    }

    // MARK: - Mode

    private func recomputeMode() {
        guard !isApplyingMode else { return }

        // 右键菜单是模态的，期间只记下待重算，菜单关闭后再统一处理。
        if contextMenuDepth > 0 {
            pendingRecompute = true
            return
        }

        let next: IslandMode

        var transients: [(mode: IslandMode, startedAt: Date)] = []

        if settings.bluetoothBannerEnabled, let banner = viewModel.bluetoothBanner {
            transients.append((.bluetooth, banner.startedAt))
        }
        if let banner = viewModel.powerBanner {
            transients.append((.power, banner.startedAt))
        }
        if let banner = viewModel.networkBanner {
            transients.append((.network, banner.startedAt))
        }

        if let latest = transients.max(by: { $0.startedAt < $1.startedAt }) {
            next = latest.mode
        } else {
            switch settings.styleMode {
            case .system:
                next = .system
            case .music:
                next = .music
            case .auto:
                let keepsMusic = viewModel.nowPlaying.hasTrack
                    && (viewModel.nowPlaying.isPlaying || (viewModel.mode == .music && ui.isExpanded))
                next = keepsMusic ? .music : .system
            }
        }

        guard next != viewModel.mode else { return }

        isApplyingMode = true
        ui.resetInteraction()
        viewModel.mode = next
        isApplyingMode = false

        layout()
    }

    // MARK: - Visibility

    func show() {
        layout()
        panel.orderFrontRegardless()
        startHoverTracking()
    }

    func hide() {
        stopHoverTracking()
        cancelScheduledCollapse()
        isApplyingMode = true
        ui.resetInteraction()
        isApplyingMode = false
        viewModel.showDetails = false
        viewModel.zoomProgress = 0
        panel.backgroundColor = .clear
        panel.orderOut(nil)
    }

    func toggleVisibility() {
        if isVisible { hide() } else { show() }
    }

    var isVisible: Bool { panel.isVisible }

    func refreshNow() {
        monitor.refreshNow()
    }

    func setUpdateInterval(_ interval: TimeInterval) {
        monitor.setUpdateInterval(interval)
    }

    // MARK: - Screen handling

    func moveToScreenUnderMouse() {
        guard let screen = ScreenGeometry.screenUnderMouse() else { return }
        cancelScheduledCollapse()
        currentScreen = screen
        currentScreenID = ScreenGeometry.screenID(screen)
        applyGeometry(for: screen)
        isApplyingMode = true
        ui.resetInteraction()
        isApplyingMode = false
        viewModel.showDetails = false
        viewModel.zoomProgress = 0
        recomputeMode()
        layout()
        show()
    }

    func refreshScreens() {
        cancelScheduledCollapse()
        isApplyingMode = true
        ui.resetInteraction()
        isApplyingMode = false
        viewModel.showDetails = false
        viewModel.zoomProgress = 0

        if let screen = ScreenGeometry.screen(withID: currentScreenID) {
            currentScreen = screen
        } else if let fallback = NSScreen.main ?? NSScreen.screens.first {
            currentScreen = fallback
            currentScreenID = ScreenGeometry.screenID(fallback)
        }
        applyGeometry(for: currentScreen)
        layout()
    }

    private func applyGeometry(for screen: NSScreen) {
        let next = IslandGeometry.current(for: screen)
        geometry = next
        viewModel.cameraGap = next.cameraGap
        viewModel.barHeight = next.barHeight
    }

    // MARK: - Hover tracking

    private func startHoverTracking() {
        guard hoverTimer == nil else { return }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            // 定时器注册在 RunLoop.main 上，闭包在非隔离上下文，这里明确回到主 actor。
            MainActor.assumeIsolated {
                self?.pollHover()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        hoverTimer = timer
        pollHover()
    }

    private func stopHoverTracking() {
        hoverTimer?.invalidate()
        hoverTimer = nil
    }

    private func pollHover() {
        guard contextMenuDepth == 0 else { return }

        switch viewModel.mode {
        case .bluetooth, .power, .network:
            ui.setHovering(false)
            return
        case .system, .music:
            break
        }

        // 拖动进度条或按住控制按钮时不要因为指针短暂离开而收起。
        if ui.isExpanded, NSEvent.pressedMouseButtons != 0 {
            return
        }

        let target = geometry.frame(
            mode: viewModel.mode,
            expanded: ui.isExpanded
        )
        ui.setHovering(target.contains(NSEvent.mouseLocation))
    }

    // MARK: - Context menu

    private func presentContextMenu() {
        let menu = NSMenu()

        let styleItem = NSMenuItem(title: "锁定样式", action: nil, keyEquivalent: "")
        styleItem.submenu = makeStyleMenu()
        menu.addItem(styleItem)

        let settingsItem = NSMenuItem(
            title: "设置…",
            action: #selector(contextOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let refresh = NSMenuItem(
            title: "立即刷新",
            action: #selector(contextRefresh),
            keyEquivalent: ""
        )
        refresh.target = self
        menu.addItem(refresh)

        let hideItem = NSMenuItem(
            title: "隐藏灵动岛",
            action: #selector(contextHide),
            keyEquivalent: ""
        )
        hideItem.target = self
        menu.addItem(hideItem)

        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: "退出灵动岛",
            action: #selector(contextQuit),
            keyEquivalent: ""
        )
        quit.target = self
        menu.addItem(quit)

        guard let contentView = panel.contentView else { return }
        let mouse = NSEvent.mouseLocation
        let desired = NSPoint(x: mouse.x + 6, y: mouse.y - 62)
        let windowPoint = panel.convertPoint(fromScreen: desired)
        let anchor = contentView.convert(windowPoint, from: nil)

        contextMenuDepth += 1
        menu.popUp(positioning: nil, at: anchor, in: contentView)
        contextMenuDepth -= 1

        if pendingRecompute {
            pendingRecompute = false
            recomputeMode()
        } else {
            ui.resetInteraction()
            recomputeMode()
        }
    }

    private func makeStyleMenu() -> NSMenu {
        let menu = NSMenu()
        for style in DisplayStyle.allCases {
            let item = NSMenuItem(
                title: style.menuTitle,
                action: #selector(selectStyle(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = style.rawValue
            item.state = settings.styleMode == style ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    @objc private func selectStyle(_ sender: NSMenuItem) {
        guard
            let raw = sender.representedObject as? String,
            let style = DisplayStyle(rawValue: raw)
        else { return }
        settings.styleMode = style
    }

    @objc private func contextOpenSettings() {
        DispatchQueue.main.async { [weak self] in
            self?.onOpenSettings?()
        }
    }

    @objc private func contextRefresh() {
        monitor.refreshNow()
    }

    @objc private func contextHide() {
        hide()
    }

    @objc private func contextQuit() {
        NSApp.terminate(nil)
    }

    // MARK: - Layout

    private func layout() {
        cancelScheduledCollapse()
        viewModel.showDetails = false
        viewModel.zoomProgress = 0
        panel.backgroundColor = .clear

        let target = geometry.frame(
            mode: viewModel.mode,
            expanded: false
        )
        panel.setFrame(target, display: true)
    }

    // MARK: - Zoom animation

    private func beginExpansion() {
        guard panel.isVisible else { return }
        guard viewModel.mode == .system || viewModel.mode == .music else { return }

        cancelScheduledCollapse()

        let target = geometry.frame(
            mode: viewModel.mode,
            expanded: true
        )

        // 窗口本身固定在展开尺寸，不横移；可见的黑色岛在窗内以顶部为中心缩放。
        panel.backgroundColor = .clear
        panel.setFrame(target, display: true)
        viewModel.showDetails = true

        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            viewModel.zoomProgress = 1
        }
    }

    private func beginCollapse() {
        guard panel.isVisible else { return }
        guard viewModel.mode == .system || viewModel.mode == .music else { return }

        cancelScheduledCollapse()
        panel.backgroundColor = .clear

        // 先缩放到收起尺寸；动画结束后再把窗口收成紧凑尺寸。
        withAnimation(.easeOut(duration: 0.28)) {
            viewModel.zoomProgress = 0
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.ui.isExpanded else { return }

            self.viewModel.zoomProgress = 0
            self.viewModel.showDetails = false

            let target = self.geometry.frame(
                mode: self.viewModel.mode,
                expanded: false
            )
            self.panel.setFrame(target, display: true)
            self.recomputeMode()
        }

        collapseWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30, execute: work)
    }

    private func cancelScheduledCollapse() {
        collapseWorkItem?.cancel()
        collapseWorkItem = nil
    }

    // MARK: - Teardown

    /// 退出前的清理：停止悬停轮询、移除右键监听，并取消挂起的塌缩与菜单状态。
    /// 五个监控服务由 AppDelegate 统一停止，这里不重复处理。
    func stop() {
        stopHoverTracking()
        if let monitor = rightClickMonitor {
            NSEvent.removeMonitor(monitor)
        }
        rightClickMonitor = nil
        cancelScheduledCollapse()
        contextMenuDepth = 0
        pendingRecompute = false
    }
}
