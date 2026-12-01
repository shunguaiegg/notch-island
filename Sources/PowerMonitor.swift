import Combine
import Foundation
import IOKit.ps

struct PowerBanner: Identifiable, Equatable {
    let id = UUID()
    let battery: Int?
    let startedAt = Date()
}

@MainActor
final class PowerMonitor: ObservableObject {

    @Published private(set) var banner: PowerBanner?

    private var timer: Timer?
    private var wasOnAC: Bool
    private var clearWorkItem: DispatchWorkItem?

    init() {
        wasOnAC = Self.isOnACPower()
        startTimer()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        clearWorkItem?.cancel()
    }

    private func startTimer() {
        // block 形式并弱引用 self，避免 Timer 与 monitor 互相持有；
        // 定时器注册在 RunLoop.main 上，因此这里显式声明已知在主线程。
        let timer = Timer(timeInterval: 1.4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.poll()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func poll() {
        let onAC = Self.isOnACPower()
        if onAC, !wasOnAC {
            showBanner()
        }
        wasOnAC = onAC
    }

    private func showBanner() {
        clearWorkItem?.cancel()

        let banner = PowerBanner(battery: Self.batteryPercent())
        self.banner = banner

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.banner?.id == banner.id else { return }
            self.banner = nil
        }
        clearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: work)
    }

    private static func isOnACPower() -> Bool {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return false
        }
        guard
            let type = IOPSGetProvidingPowerSourceType(snapshot)?.takeRetainedValue() as String?
        else {
            return false
        }
        return type == (kIOPSACPowerValue as String)
    }

    private static func batteryPercent() -> Int? {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return nil
        }
        guard
            let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else {
            return nil
        }

        for source in sources {
            guard
                let description = IOPSGetPowerSourceDescription(snapshot, source)?
                    .takeUnretainedValue() as? [String: Any]
            else { continue }

            guard
                let current = description[kIOPSCurrentCapacityKey as String] as? Int,
                let maximum = description[kIOPSMaxCapacityKey as String] as? Int,
                maximum > 0
            else { continue }

            return min(100, max(0, Int((Double(current) / Double(maximum) * 100).rounded())))
        }
        return nil
    }
}
