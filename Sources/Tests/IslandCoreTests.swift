import Darwin
import Foundation

/// 零依赖单测入口：`sh scripts/test.sh` 编译并运行（不引入 XCTest/SwiftPM）。
@main
struct IslandCoreTests {
    nonisolated(unsafe) static var failures = 0

    static func check(_ condition: Bool, _ name: String) {
        if condition {
            print("PASS  \(name)")
        } else {
            failures += 1
            print("FAIL  \(name)")
        }
    }

    static func approx(_ lhs: Double, _ rhs: Double, _ epsilon: Double = 1e-9) -> Bool {
        abs(lhs - rhs) <= epsilon
    }

    static func main() {
        // MARK: CPU
        let previous = CPUTicksSample(user: 100, system: 50, idle: 850, nice: 0)
        let current = CPUTicksSample(user: 200, system: 100, idle: 1700, nice: 0)
        if let raw = CPUMath.rawUsage(previous: previous, current: current) {
            check(approx(raw, 0.15), "CPU 原始占用率 = 15%")
        } else {
            check(false, "CPU 原始占用率可计算")
        }
        check(CPUMath.rawUsage(previous: previous, current: previous) == nil, "CPU 无进展返回 nil")
        check(approx(CPUMath.smoothed(nil, raw: 0.4, factor: 0.28), 0.4), "CPU 首次采样不平滑")
        check(
            approx(CPUMath.smoothed(0.5, raw: 0.1, factor: 0.28), 0.5 * 0.28 + 0.1 * 0.72),
            "CPU EMA 公式"
        )
        let idleResetPrevious = CPUTicksSample(user: 1, system: 0, idle: 0, nice: 0)
        let idleResetCurrent = CPUTicksSample(user: 2, system: 0, idle: 0, nice: 0)
        if let raw = CPUMath.rawUsage(previous: idleResetPrevious, current: idleResetCurrent) {
            check(approx(raw, 1.0), "CPU idle 回绕按 0 处理")
        } else {
            check(false, "CPU idle 回绕可计算")
        }

        // MARK: Memory
        let counts = MemoryCounts(
            internalPages: 1000,
            purgeablePages: 100,
            wiredPages: 200,
            compressedPages: 50
        )
        let memory = MemoryMath.used(counts: counts, pageSize: 4096, total: 4096 * 2000)
        check(memory.used == 1150 * 4096, "内存 used 字节数")
        check(approx(memory.usage, 0.575), "内存使用率")
        let underflow = MemoryCounts(internalPages: 10, purgeablePages: 100, wiredPages: 0, compressedPages: 0)
        check(MemoryMath.used(counts: underflow, pageSize: 1, total: 100).used == 0, "内存下溢保护")
        let capped = MemoryCounts(internalPages: 1000, purgeablePages: 0, wiredPages: 1000, compressedPages: 1000)
        check(MemoryMath.used(counts: capped, pageSize: 1, total: 500).used == 500, "内存封顶物理内存")

        // MARK: Lyrics
        let lrc = "[00:12.34]Hello\n[00:10][00:20.5]World\n[00:12]NoFraction\n[offset:500]"
        let lines = LyricsParser.parseSynced(lrc)
        check(lines.count == 4, "LRC 行数（多标签展开）")
        check(approx(lines[0].time, 10.5) && lines[0].text == "World", "LRC 多标签与 offset")
        check(approx(lines[1].time, 12.5) && lines[1].text == "NoFraction", "LRC 无小数秒")
        check(approx(lines[2].time, 12.84) && lines[2].text == "Hello", "LRC 厘秒小数")
        check(approx(lines[3].time, 21.0), "LRC 第二标签时间")
        check(lines.map(\.time) == lines.map(\.time).sorted(), "LRC 结果按时间排序")
        check(LyricsParser.parseSynced("[00:05]").isEmpty, "LRC 空文本行跳过")
        check(LyricsParser.parseSynced("no tags at all").isEmpty, "LRC 无标签返回空")

        // MARK: Geometry
        let spec = IslandFrameMath.Spec(
            leftWidth: 228,
            rightWidth: 228,
            cameraGap: 179,
            height: 200,
            centerX: 735,
            screenMinX: 0,
            screenMaxX: 1470,
            screenMaxY: 956
        )
        let frame = IslandFrameMath.frame(spec)
        check(frame.width == 635, "几何宽度 = 左 + 缺口 + 右")
        check(frame.origin.y == 756, "几何贴顶")
        check(approx(Double(frame.origin.x + 228 + 179 / 2), 735), "相机缺口中心对齐 centerX")
        let clampedSpec = IslandFrameMath.Spec(
            leftWidth: 228,
            rightWidth: 228,
            cameraGap: 179,
            height: 200,
            centerX: 10,
            screenMinX: 0,
            screenMaxX: 1470,
            screenMaxY: 956
        )
        check(IslandFrameMath.frame(clampedSpec).origin.x == 2, "几何左边界夹取")

        // MARK: Scrubber
        check(approx(ScrubberMath.fraction(x: 50, width: 200), 0.25), "拖动比例")
        check(ScrubberMath.fraction(x: -10, width: 200) == 0, "拖动比例下限")
        check(ScrubberMath.fraction(x: 300, width: 200) == 1, "拖动比例上限")
        check(ScrubberMath.fraction(x: 10, width: 0) == 0, "拖动宽度为 0")
        check(approx(ScrubberMath.time(fraction: 0.25, duration: 200), 50), "拖动映射时间")
        check(ScrubberMath.time(fraction: 0.5, duration: 0) == 0, "时长为 0 返回 0")

        // MARK: Battery
        check(
            BatteryLevelMath.resolve(single: 40, combined: 90, left: 10, right: 20, caseLevel: 30) == 90,
            "电量优先 combined"
        )
        check(
            BatteryLevelMath.resolve(single: 40, combined: 0, left: 10, right: 20, caseLevel: 30) == 40,
            "电量优先 single"
        )
        check(
            BatteryLevelMath.resolve(single: 0, combined: 0, left: 10, right: 20, caseLevel: 30) == 20,
            "电量左右取最大"
        )
        check(
            BatteryLevelMath.resolve(single: nil, combined: nil, left: nil, right: nil, caseLevel: 30) == 30,
            "电量回退 case"
        )
        check(
            BatteryLevelMath.resolve(single: 0, combined: 0, left: 0, right: 0, caseLevel: 0) == nil,
            "电量 0 视为未知"
        )
        check(
            BatteryLevelMath.resolve(single: 200, combined: nil, left: nil, right: nil, caseLevel: nil) == nil,
            "电量 >100 无效"
        )

        // MARK: Mode
        let base = ModeResolver.Input(
            style: .auto,
            bluetoothStartedAt: nil,
            powerStartedAt: nil,
            networkStartedAt: nil,
            hasTrack: false,
            isPlaying: false,
            currentMode: .system,
            isExpanded: false
        )
        check(ModeResolver.resolve(base) == .system, "模式 auto 空闲回落 system")
        var playing = base
        playing.hasTrack = true
        playing.isPlaying = true
        check(ModeResolver.resolve(playing) == .music, "模式 auto 播放时 music")
        var pausedExpanded = base
        pausedExpanded.hasTrack = true
        pausedExpanded.currentMode = .music
        pausedExpanded.isExpanded = true
        check(ModeResolver.resolve(pausedExpanded) == .music, "模式 auto 暂停但展开保持 music")
        var transient = base
        transient.style = .system
        transient.bluetoothStartedAt = Date(timeIntervalSince1970: 1)
        check(ModeResolver.resolve(transient) == .bluetooth, "模式瞬时提示优先")
        var latest = base
        latest.powerStartedAt = Date(timeIntervalSince1970: 100)
        latest.networkStartedAt = Date(timeIntervalSince1970: 200)
        check(ModeResolver.resolve(latest) == .network, "模式最近提示胜出")
        var musicLock = base
        musicLock.style = .music
        check(ModeResolver.resolve(musicLock) == .music, "模式锁定 music")

        print(failures == 0 ? "ALL TESTS PASSED" : "\(failures) TEST(S) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
