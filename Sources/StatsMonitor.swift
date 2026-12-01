import Combine
import Darwin.Mach
import Foundation

/// 读取 Mach 内核计数器，提供 CPU / 内存的实时读数。
/// 所有发布都发生在主线程，供 SwiftUI 直接消费。
@MainActor
final class StatsMonitor: ObservableObject {

    // MARK: - Published state

    @Published private(set) var cpuUsage: Double = 0
    @Published private(set) var memoryUsage: Double = 0
    @Published private(set) var memoryUsed: UInt64 = 0
    @Published private(set) var memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    @Published private(set) var cpuHistory: [Double] = Array(repeating: 0, count: 44)
    @Published private(set) var memoryHistory: [Double] = Array(repeating: 0, count: 44)
    @Published private(set) var updateInterval: TimeInterval = 1.0

    let coreCount = ProcessInfo.processInfo.processorCount

    // MARK: - Private state

    private var timer: Timer?
    private var previousTicks: CPUTicksSample?
    private var smoothedCPU: Double?

    private let historyLength = 44
    private let cpuSmoothing = 0.28

    init() {
        memoryTotal = ProcessInfo.processInfo.physicalMemory
        refreshMemory(appendHistory: false)
        previousTicks = Self.readCPUTicks()
        startTimer()
    }

    // MARK: - Public API

    func setUpdateInterval(_ interval: TimeInterval) {
        guard interval > 0, abs(interval - updateInterval) > 0.001 else { return }
        updateInterval = interval
        startTimer()
    }

    func refreshNow() {
        sample()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Sampling

    private func startTimer() {
        timer?.invalidate()
        // block 形式并弱引用 self，避免 Timer 与 monitor 互相持有；
        // 定时器注册在 RunLoop.main 上，因此这里显式声明已知在主线程。
        let newTimer = Timer(timeInterval: updateInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.timerFired()
            }
        }
        // .common 模式保证菜单打开、窗口拖拽时仍然刷新。
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func timerFired() {
        sample()
    }

    private func sample() {
        refreshCPU()
        refreshMemory(appendHistory: true)
    }

    private func refreshCPU() {
        guard let current = Self.readCPUTicks() else { return }

        defer { previousTicks = current }
        guard let previous = previousTicks,
              let rawUsage = CPUMath.rawUsage(previous: previous, current: current) else { return }

        let isFirstSample = smoothedCPU == nil
        let value = CPUMath.clamped(CPUMath.smoothed(smoothedCPU, raw: rawUsage, factor: cpuSmoothing))
        self.smoothedCPU = value
        cpuUsage = value

        if isFirstSample {
            // 首次采样铺满历史，折线从当前水位开始，而不是从 0 拉一条斜线。
            cpuHistory = Array(repeating: cpuUsage, count: historyLength)
        } else {
            append(cpuUsage, to: &cpuHistory)
        }
    }

    private func refreshMemory(appendHistory: Bool) {
        let sample = Self.readMemory()
        // 只在总量变化时才发布，避免每秒无意义的 @Published 抖动。
        if memoryTotal != sample.total {
            memoryTotal = sample.total
        }
        memoryUsed = sample.used
        memoryUsage = sample.usage
        if appendHistory {
            append(memoryUsage, to: &memoryHistory)
        } else {
            memoryHistory = Array(repeating: memoryUsage, count: historyLength)
        }
    }

    private func append(_ value: Double, to history: inout [Double]) {
        while history.count >= historyLength {
            history.removeFirst()
        }
        history.append(value.clamped(to: 0...1))
    }

    // MARK: - Mach counters

    private static func readCPUTicks() -> CPUTicksSample? {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride
        )

        let result = withUnsafeMutablePointer(to: &load) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, rebound, &count)
            }
        }

        guard result == KERN_SUCCESS else { return nil }

        return CPUTicksSample(
            user: UInt64(load.cpu_ticks.0),
            system: UInt64(load.cpu_ticks.1),
            idle: UInt64(load.cpu_ticks.2),
            nice: UInt64(load.cpu_ticks.3)
        )
    }

    private static func readMemory() -> (used: UInt64, total: UInt64, usage: Double) {
        let total = ProcessInfo.processInfo.physicalMemory

        var statistics = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )

        let result = withUnsafeMutablePointer(to: &statistics) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return (0, total, 0)
        }

        // 用 host_page_size 读取页大小：vm_kernel_page_size 是共享可变全局，
        // Swift 6 严格并发下不可直接引用。
        var hostPageSize: vm_size_t = 0
        guard host_page_size(mach_host_self(), &hostPageSize) == KERN_SUCCESS else {
            return (0, total, 0)
        }
        let pageSize = UInt64(hostPageSize)
        // internal_page_count 是应用匿名内存，不含 file-backed 文件缓存；
        // 再减去 purgeable（系统可随时回收的缓存），然后加上联动内存与压缩内存。
        // 具体公式在 IslandCore.MemoryMath 中，便于单元测试。
        let counts = MemoryCounts(
            internalPages: UInt64(statistics.internal_page_count),
            purgeablePages: UInt64(statistics.purgeable_count),
            wiredPages: UInt64(statistics.wire_count),
            compressedPages: UInt64(statistics.compressor_page_count)
        )
        let memory = MemoryMath.used(counts: counts, pageSize: pageSize, total: total)
        return (memory.used, total, memory.usage)
    }
}

private extension Comparable {
    func clamped(to limits: ClosedRange<Self>) -> Self {
        min(max(self, limits.lowerBound), limits.upperBound)
    }
}
