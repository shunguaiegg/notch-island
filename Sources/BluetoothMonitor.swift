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

    private var timer: Timer?
    private var knownConnected: Set<String> = []
    private var clearWorkItem: DispatchWorkItem?
    private var didRunDemo = false

    init() {
        knownConnected = Set(connectedDevices().map { address(of: $0) })
        startTimer()

        if ProcessInfo.processInfo.environment["DYNAMIC_ISLAND_DEMO_BLUETOOTH"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self, !self.didRunDemo, let device = self.connectedDevices().first else { return }
                self.didRunDemo = true
                self.showBanner(for: device)
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        clearWorkItem?.cancel()
    }

    // MARK: - Polling

    private func startTimer() {
        let timer = Timer(
            timeInterval: 1.3,
            target: self,
            selector: #selector(poll),
            userInfo: nil,
            repeats: true
        )
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func poll() {
        let devices = connectedDevices()
        let current = Set(devices.map { address(of: $0) })

        for device in devices {
            let deviceAddress = address(of: device)
            if !knownConnected.contains(deviceAddress) {
                showBanner(for: device)
            }
        }

        if let banner, !current.contains(banner.address) {
            clearBanner()
        }

        knownConnected = current
    }

    private func connectedDevices() -> [IOBluetoothDevice] {
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        return paired.filter { $0.isConnected() }
    }

    private func address(of device: IOBluetoothDevice) -> String {
        (device.addressString ?? device.name ?? UUID().uuidString).lowercased()
    }

    // MARK: - Banner

    private func showBanner(for device: IOBluetoothDevice) {
        clearWorkItem?.cancel()

        let id = UUID()
        let deviceAddress = address(of: device)
        let name = device.name ?? "蓝牙设备"
        let banner = BluetoothBanner(
            id: id,
            address: deviceAddress,
            name: name,
            symbol: symbolName(for: device, name: name),
            battery: batteryLevel(of: device),
            startedAt: Date()
        )
        self.banner = banner

        // 连接瞬间电量字段可能还没就绪，稍后补几次。
        for delay in [0.6, 1.5, 2.8] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.banner?.id == id else { return }
                guard let current = self.connectedDevices().first(where: { self.address(of: $0) == deviceAddress }) else { return }
                let level = self.batteryLevel(of: current)
                if let level, level != self.banner?.battery {
                    self.banner?.battery = level
                }
            }
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.banner?.id == id else { return }
            self.banner = nil
        }
        clearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: work)
    }

    private func clearBanner() {
        clearWorkItem?.cancel()
        clearWorkItem = nil
        banner = nil
    }

    // MARK: - Device type

    private func symbolName(for device: IOBluetoothDevice, name: String) -> String {
        let major = Int(device.deviceClassMajor)
        let minor = Int(device.deviceClassMinor)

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

    private func batteryLevel(of device: IOBluetoothDevice) -> Int? {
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

        if combined > 0 { return combined }
        if single > 0 { return single }
        if max(left, right) > 0 { return max(left, right) }
        if caseLevel > 0 { return caseLevel }
        return nil
    }
}
