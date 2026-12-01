import Combine
import Foundation
import IOBluetooth
import ObjectiveC

struct BluetoothBanner: Equatable {
    let id: UUID
    let address: String
    let name: String
    let symbol: String
    var battery: Int?
    let startedAt: Date

    var batteryFraction: Double {
        guard let battery else { return 0 }
        return min(max(Double(battery) / 100.0, 0), 1)
    }
}

/// 轮询已配对的蓝牙设备，发现新连接后展示 5 秒提示。
@MainActor
final class BluetoothMonitor: ObservableObject {

    @Published private(set) var banner: BluetoothBanner?

    /// IOBluetooth 的框架对象不能跨线程传递，后台查询只带出这份值类型快照。
    private struct DeviceSnapshot: Sendable {
        let address: String
        let name: String
        let major: Int
        let minor: Int
        let battery: Int?
    }

    private var timer: Timer?
    private var knownConnected: Set<String> = []
    private var clearWorkItem: DispatchWorkItem?
    private var didRunDemo = false
    private var isPolling = false
    private var hasSeededKnown = false

    /// IOBluetooth 不是线程安全的，所有查询串行地排到这条私有队列；
    /// 主线程只消费快照，不接触 IOBluetooth 对象。
    private let bluetoothQueue = DispatchQueue(label: "dynamic-island.bluetooth-monitor")

    init() {
        start()

        if ProcessInfo.processInfo.environment["DYNAMIC_ISLAND_DEMO_BLUETOOTH"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self, self.timer != nil else { return }
                self.requestSnapshots { [weak self] snapshots in
                    guard let self, !self.didRunDemo, let first = snapshots.first else { return }
                    self.didRunDemo = true
                    self.showBanner(for: first)
                }
            }
        }
    }

    /// 幂等启动轮询；设置关闭时不会进行任何 IOBluetooth 查询。
    func start() {
        guard timer == nil else { return }
        startTimer()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        clearWorkItem?.cancel()
        banner = nil
        hasSeededKnown = false
    }

    // MARK: - Polling

    private func startTimer() {
        // block 形式并弱引用 self，避免 Timer 与 monitor 互相持有；
        // 定时器注册在 RunLoop.main 上，因此这里显式声明已知在主线程。
        let timer = Timer(timeInterval: 1.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.poll()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func poll() {
        // 上一轮还没返回时跳过本轮，避免慢查询堆积。
        guard !isPolling else { return }
        isPolling = true
        requestSnapshots { [weak self] snapshots in
            self?.handle(snapshots)
        }
    }

    /// 在私有串行队列上完成全部 IOBluetooth 调用，只把值类型快照送回主线程。
    private func requestSnapshots(completion: @escaping @MainActor @Sendable ([DeviceSnapshot]) -> Void) {
        bluetoothQueue.async {
            let snapshots = Self.collectSnapshots()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    completion(snapshots)
                }
            }
        }
    }

    private func handle(_ snapshots: [DeviceSnapshot]) {
        isPolling = false
        // 已 stop 的监控丢弃迟到的结果。
        guard timer != nil else { return }

        let current = Set(snapshots.map { $0.address })

        // 第一次结果只记录基线，避免把启动时已连接的设备当成“新连接”。
        guard hasSeededKnown else {
            hasSeededKnown = true
            knownConnected = current
            return
        }

        for snapshot in snapshots where !knownConnected.contains(snapshot.address) {
            showBanner(for: snapshot)
        }

        if let banner, !current.contains(banner.address) {
            clearBanner()
        }

        knownConnected = current
    }

    // MARK: - Snapshot collection (background)

    /// 只在这个方法内接触 IOBluetooth 对象；离开时把需要的字段复制成值类型。
    private nonisolated static func collectSnapshots() -> [DeviceSnapshot] {
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        return paired.compactMap { device in
            guard device.isConnected() else { return nil }
            // 地址每台设备每轮只解析一次，后续逻辑全部使用快照里的字符串。
            let address = (device.addressString ?? device.name ?? UUID().uuidString).lowercased()
            return DeviceSnapshot(
                address: address,
                name: device.name ?? "蓝牙设备",
                major: Int(device.deviceClassMajor),
                minor: Int(device.deviceClassMinor),
                battery: batteryLevel(of: device)
            )
        }
    }

    // MARK: - Banner

    private func showBanner(for snapshot: DeviceSnapshot) {
        clearWorkItem?.cancel()

        let id = UUID()
        let banner = BluetoothBanner(
            id: id,
            address: snapshot.address,
            name: snapshot.name,
            symbol: Self.symbolName(major: snapshot.major, minor: snapshot.minor, name: snapshot.name),
            battery: snapshot.battery,
            startedAt: Date()
        )
        self.banner = banner

        // 连接瞬间电量字段可能还没就绪，稍后补几次。
        for delay in [0.6, 1.5, 2.8] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.banner?.id == id else { return }
                self.refreshBattery(for: snapshot.address, bannerID: id)
            }
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.banner?.id == id else { return }
            self.banner = nil
        }
        clearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: work)
    }

    /// 延迟补电量：重新在后台队列查询，回到主线程只更新现有 banner。
    private func refreshBattery(for deviceAddress: String, bannerID: UUID) {
        requestSnapshots { [weak self] snapshots in
            guard let self, self.banner?.id == bannerID else { return }
            guard let snapshot = snapshots.first(where: { $0.address == deviceAddress }) else { return }
            if let level = snapshot.battery, level != self.banner?.battery {
                self.banner?.battery = level
            }
        }
    }

    private func clearBanner() {
        clearWorkItem?.cancel()
        clearWorkItem = nil
        banner = nil
    }

    // MARK: - Device type

    private nonisolated static func symbolName(major: Int, minor: Int, name: String) -> String {
        switch major {
        case 4: // Audio
            switch minor {
            case 5, 0x0a:
                return "hifispeaker.fill"
            default:
                return "headphones"
            }
        case 5: // Peripheral
            switch minor & 0xf0 {
            case 0x10:
                return "keyboard.fill"
            case 0x20:
                return "computermouse.fill"
            case 0x30:
                return "keyboard"
            default:
                break
            }
        case 1:
            return "laptopcomputer"
        case 2:
            return "iphone"
        case 6:
            return "printer.fill"
        case 7:
            return "applewatch"
        case 9:
            return "heart.fill"
        default:
            break
        }

        let lower = name.lowercased()
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("鼠标") || lower.contains("mouse") { return "computermouse.fill" }
        if lower.contains("键盘") || lower.contains("keyboard") { return "keyboard.fill" }
        if lower.contains("耳机") || lower.contains("headphone") || lower.contains("headset") {
            return "headphones"
        }
        if lower.contains("音箱") || lower.contains("speaker") { return "hifispeaker.fill" }
        return "dot.radiowaves.left.and.right"
    }

    // MARK: - Battery (private IOBluetoothDevice accessors)

    private typealias ByteGetter = @convention(c) (AnyObject, Selector) -> UInt8

    /// 读取私有电量 selector。0 表示未知；>100 是私有接口的无效读数。
    private nonisolated static func batteryLevel(of device: IOBluetoothDevice) -> Int? {
        func value(_ name: String) -> UInt8? {
            let selector = NSSelectorFromString(name)
            guard let method = class_getInstanceMethod(object_getClass(device), selector) else {
                return nil
            }
            let getter = unsafeBitCast(method_getImplementation(method), to: ByteGetter.self)
            return getter(device, selector)
        }

        let single = Int(value("batteryPercentSingle") ?? 0)
        let combined = Int(value("batteryPercentCombined") ?? 0)
        let left = Int(value("batteryPercentLeft") ?? 0)
        let right = Int(value("batteryPercentRight") ?? 0)
        let caseLevel = Int(value("batteryPercentCase") ?? 0)

        let level: Int
        if combined > 0 {
            level = combined
        } else if single > 0 {
            level = single
        } else if max(left, right) > 0 {
            level = max(left, right)
        } else if caseLevel > 0 {
            level = caseLevel
        } else {
            return nil
        }

        guard level <= 100 else { return nil }
        return level
    }
}
