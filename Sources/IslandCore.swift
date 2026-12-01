import CoreGraphics
import Foundation

// MARK: - CPU

/// 相邻两次 `host_statistics(HOST_CPU_LOAD_INFO)` 采样的累计 tick。
struct CPUTicksSample: Equatable {
    var user: UInt64
    var system: UInt64
    var idle: UInt64
    var nice: UInt64

    var total: UInt64 { user + system + idle + nice }
}

enum CPUMath {
    /// 由相邻两次采样计算原始占用率；样本无进展时返回 nil。
    static func rawUsage(previous: CPUTicksSample, current: CPUTicksSample) -> Double? {
        guard current.total > previous.total else { return nil }
        let totalDelta = current.total - previous.total
        // idle 计数回绕/重置时按 0 处理，避免无符号下溢。
        let idleDelta = current.idle >= previous.idle ? current.idle - previous.idle : 0
        return 1.0 - (Double(idleDelta) / Double(totalDelta))
    }

    /// 指数滑动平均；首次采样直接采用原始值。
    static func smoothed(_ previous: Double?, raw: Double, factor: Double) -> Double {
        guard let previous else { return raw }
        return previous * factor + raw * (1 - factor)
    }

    static func clamped(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}

// MARK: - Memory

/// 与内存公式相关的 `vm_statistics64` 页计数（来自 Mach 计数器）。
struct MemoryCounts {
    var internalPages: UInt64
    var purgeablePages: UInt64
    var wiredPages: UInt64
    var compressedPages: UInt64
}

enum MemoryMath {
    /// 与活动监视器口径一致：匿名内存 − 可回收缓存 + 联动内存 + 压缩内存，封顶物理内存。
    static func used(
        counts: MemoryCounts,
        pageSize: UInt64,
        total: UInt64
    ) -> (used: UInt64, usage: Double) {
        let internalBytes = counts.internalPages * pageSize
        let purgeableBytes = counts.purgeablePages * pageSize
        let appMemory = internalBytes > purgeableBytes ? internalBytes - purgeableBytes : 0
        let rawUsed = appMemory + counts.wiredPages * pageSize + counts.compressedPages * pageSize
        let used = min(rawUsed, total)
        let usage = total > 0 ? Double(used) / Double(total) : 0
        return (used, min(max(usage, 0), 1))
    }
}

// MARK: - Lyrics

struct LyricLine: Equatable {
    let time: TimeInterval
    let text: String
}

enum LyricsParser {
    static let maxLines = 2000

    private static let timeTag = try! NSRegularExpression(
        pattern: #"\[(\d{1,3}):([0-5]?\d)(?:[.:](\d{1,3}))?\]"#
    )

    private static let offsetTag = try! NSRegularExpression(
        pattern: #"\[offset:\s*([+-]?\d+)\s*\]"#
    )

    /// 解析 LRC 同步歌词：支持多时间标签、1–3 位小数、全局 offset，并按时间排序。
    static func parseSynced(_ raw: String) -> [LyricLine] {
        var result: [LyricLine] = []
        let offset = offsetSeconds(in: raw)

        outer: for rawLine in raw.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            let nsLine = line as NSString
            let matches = timeTag.matches(in: line, range: NSRange(location: 0, length: nsLine.length))
            guard let last = matches.last else { continue }

            let text = nsLine
                .substring(from: last.range.location + last.range.length)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            for match in matches {
                guard
                    let minuteRange = Range(match.range(at: 1), in: line),
                    let secondRange = Range(match.range(at: 2), in: line),
                    let minutes = Double(line[minuteRange]),
                    let seconds = Double(line[secondRange])
                else { continue }

                var fraction = 0.0
                if let fractionRange = Range(match.range(at: 3), in: line) {
                    fraction = (Double(line[fractionRange]) ?? 0) / pow(10, Double(line[fractionRange].count))
                }

                result.append(LyricLine(time: minutes * 60 + seconds + fraction + offset, text: text))
                if result.count >= maxLines { break outer }
            }
        }

        return result.sorted { $0.time < $1.time }
    }

    /// 解析 LRC 全局 [offset:±毫秒] 标记，返回偏移秒数；缺失或非法时为 0。
    static func offsetSeconds(in raw: String) -> TimeInterval {
        let nsRaw = raw as NSString
        guard
            let match = offsetTag.firstMatch(in: raw, range: NSRange(location: 0, length: nsRaw.length)),
            let range = Range(match.range(at: 1), in: raw),
            let milliseconds = Double(raw[range])
        else {
            return 0
        }
        return milliseconds / 1000
    }
}

// MARK: - Island geometry

enum IslandFrameMath {
    struct Spec {
        var leftWidth: CGFloat
        var rightWidth: CGFloat
        var cameraGap: CGFloat
        var height: CGFloat
        var centerX: CGFloat
        var screenMinX: CGFloat
        var screenMaxX: CGFloat
        var screenMaxY: CGFloat
    }

    /// 计算贴顶面板矩形：相机缺口中心对齐 centerX，并在屏幕边界内夹取。
    static func frame(_ spec: Spec) -> CGRect {
        let width = spec.leftWidth + spec.cameraGap + spec.rightWidth
        let gapOffset = spec.leftWidth + spec.cameraGap / 2
        let minX = spec.screenMinX + 2
        let maxX = spec.screenMaxX - width - 2
        let x = min(max(spec.centerX - gapOffset, minX), maxX)
        return CGRect(
            x: x,
            y: spec.screenMaxY - spec.height,
            width: width,
            height: spec.height
        )
    }
}

// MARK: - Scrubber

enum ScrubberMath {
    static func fraction(x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        return min(max(Double(x / width), 0), 1)
    }

    static func time(fraction: Double, duration: TimeInterval) -> TimeInterval {
        guard duration > 0 else { return 0 }
        return min(max(fraction, 0), 1) * duration
    }
}

// MARK: - Battery

enum BatteryLevelMath {
    /// 优先级：combined > single > max(left, right) > case；0 表示未知，>100 视为无效。
    static func resolve(
        single: UInt8?,
        combined: UInt8?,
        left: UInt8?,
        right: UInt8?,
        caseLevel: UInt8?
    ) -> Int? {
        func valid(_ value: UInt8?) -> Int? {
            guard let value else { return nil }
            let level = Int(value)
            guard level > 0, level <= 100 else { return nil }
            return level
        }

        if let combined = valid(combined) { return combined }
        if let single = valid(single) { return single }
        if let maximum = [valid(left), valid(right)].compactMap({ $0 }).max() { return maximum }
        if let caseLevel = valid(caseLevel) { return caseLevel }
        return nil
    }
}

// MARK: - Mode arbitration

enum IslandMode: Equatable {
    case system
    case music
    case bluetooth
    case power
    case network
}

enum StyleChoice: Equatable {
    case auto
    case system
    case music
}

enum ModeResolver {
    struct Input {
        var style: StyleChoice
        var bluetoothStartedAt: Date?
        var powerStartedAt: Date?
        var networkStartedAt: Date?
        var hasTrack: Bool
        var isPlaying: Bool
        var currentMode: IslandMode
        var isExpanded: Bool
    }

    /// 瞬时提示优先（最近开始者胜）；否则按样式回落，auto 在播放时保持音乐。
    static func resolve(_ input: Input) -> IslandMode {
        var transients: [(mode: IslandMode, startedAt: Date)] = []
        if let startedAt = input.bluetoothStartedAt { transients.append((.bluetooth, startedAt)) }
        if let startedAt = input.powerStartedAt { transients.append((.power, startedAt)) }
        if let startedAt = input.networkStartedAt { transients.append((.network, startedAt)) }

        if let latest = transients.max(by: { $0.startedAt < $1.startedAt }) {
            return latest.mode
        }

        switch input.style {
        case .system:
            return .system
        case .music:
            return .music
        case .auto:
            let keepsMusic = input.hasTrack
                && (input.isPlaying || (input.currentMode == .music && input.isExpanded))
            return keepsMusic ? .music : .system
        }
    }
}
