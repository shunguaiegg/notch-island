import AppKit
import Combine
import CryptoKit
import Darwin
import Foundation

struct NowPlayingState {
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var duration: TimeInterval = 0
    var elapsed: TimeInterval = 0
    var playbackRate: Double = 0
    var isPlaying: Bool = false
    var contentID: String = ""
    var artwork: NSImage?
    var fetchedAt: Date = .distantPast

    var hasTrack: Bool { !title.isEmpty }

    var currentPosition: TimeInterval {
        guard isPlaying, playbackRate > 0 else { return elapsed }
        let position = elapsed + Date().timeIntervalSince(fetchedAt) * playbackRate
        if duration > 0 {
            return min(max(position, 0), duration)
        }
        return max(position, 0)
    }
}

/// 歌词缓存的键：用结构化字段代替拼接字符串，标题含 "|" 时也不会串歌。
private struct LyricsKey: Hashable {
    let title: String
    let artist: String
    let roundedDuration: Int
}

/// 后台队列解析出的纯值快照；主线程只做状态套用与 NSImage 创建。
private struct PollSnapshot: Sendable {
    let title: String
    let artist: String
    let album: String
    let duration: TimeInterval
    let elapsed: TimeInterval
    let rate: Double
    let playing: Bool
    let contentID: String
    let artworkData: Data?
}

/// 一次轮询的后台结果：区分「无在播（null）」「解析失败」与正常快照。
private enum PollResult: Sendable {
    case snapshot(PollSnapshot)
    case absent
    case invalid
}

/// 通过随 App 打包的 MediaRemote 适配器读取系统“正在播放”信息。
/// 适配器由 /usr/bin/perl 加载，每 1.2 秒读取一次。
@MainActor
final class NowPlayingService: ObservableObject {

    @Published private(set) var state = NowPlayingState()
    @Published private(set) var lyricText = "暂无歌词"
    @Published private(set) var isAvailable = true

    var isLyricsEnabled = false {
        didSet {
            guard oldValue != isLyricsEnabled else { return }
            if isLyricsEnabled {
                // 与 README 的隐私承诺一致：只有正在播放时才发起歌词请求。
                if state.hasTrack, state.isPlaying, lyrics == nil {
                    fetchLyrics(for: state)
                }
                updateLyricLine()
            } else {
                lyricsTask?.cancel()
                lyricsTask = nil
                lyrics = nil
                lyricsKey = nil
                // 关闭歌词即清空内存中的听歌历史相关缓存（LRU 与负缓存）。
                lyricsCache.removeAll()
                lyricsCacheOrder.removeAll()
                missRetryAt.removeAll()
                missBackoff.removeAll()
                setLyricText("歌词已关闭")
            }
        }
    }

    private let scriptPath: String?
    private let dylibPath: String?

    private var pollTimer: Timer?
    private var tickTimer: Timer?
    private var isPolling = false
    private var stopped = false
    private var emptyPolls = 0
    private var failedPolls = 0

    private var lyrics: Lyrics?
    private var lyricsTask: Task<Void, Never>?
    private var lyricsKey: LyricsKey?
    private var lyricsCache: [LyricsKey: Lyrics] = [:]
    private var lyricsCacheOrder: [LyricsKey] = []    // 由旧到新，头部是最久未用的键
    private var missRetryAt: [LyricsKey: Date] = [:]  // 负缓存：该键最早可重试时间
    private var missBackoff: [LyricsKey: TimeInterval] = [:]
    private var currentTrackKey = ""
    private var lastContentID = ""
    private var lastArtwork: NSImage?

    init() {
        scriptPath = Bundle.main.url(forResource: "mediaremote-mini", withExtension: "pl")?.path
        dylibPath = Bundle.main.url(forResource: "MediaRemoteMini", withExtension: "dylib")?.path

        // 隔离属性只需在启动时剥离一次，避免每次轮询重复修改包内文件。
        if let scriptPath, let dylibPath {
            Self.stripQuarantine(scriptPath)
            Self.stripQuarantine(dylibPath)
        }

        // 校验随包 helper 与构建时写入 Info.plist 的 SHA-256 一致；
        // 期望值缺失（旧构建）时放行，存在但不匹配时禁用媒体功能。
        isAvailable = scriptPath != nil && dylibPath != nil
            && Self.verifyBundledHelper(scriptPath: scriptPath, dylibPath: dylibPath)

        startTimers()
        if isAvailable {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.poll()
            }
        }
    }

    func stop() {
        stopped = true
        pollTimer?.invalidate()
        pollTimer = nil
        tickTimer?.invalidate()
        tickTimer = nil
        lyricsTask?.cancel()
        lyricsTask = nil
    }

    // MARK: - Playback controls

    func togglePlayback() {
        let position = state.currentPosition
        let wasPlaying = state.isPlaying

        MediaRemoteControl.shared.togglePlayPause()

        state.elapsed = position
        state.isPlaying = !wasPlaying
        state.playbackRate = wasPlaying ? 0 : 1
        state.fetchedAt = Date()
    }

    func nextTrack() {
        MediaRemoteControl.shared.nextTrack()
        state.elapsed = 0
        state.fetchedAt = Date()
    }

    func previousTrack() {
        MediaRemoteControl.shared.previousTrack()
        state.elapsed = 0
        state.fetchedAt = Date()
    }

    func seek(to seconds: TimeInterval) {
        let upperBound = state.duration > 0 ? state.duration : max(seconds, 0)
        let target = min(max(seconds, 0), upperBound)

        state.elapsed = target
        state.fetchedAt = Date()
        MediaRemoteControl.shared.seek(to: target)
    }

    // MARK: - Timers

    private func startTimers() {
        // block 形式并弱引用 self，避免 Timer 与 service 互相持有；
        // 定时器注册在 RunLoop.main 上，因此这里显式声明已知在主线程。
        let poll = Timer(timeInterval: 1.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.poll()
            }
        }
        RunLoop.main.add(poll, forMode: .common)
        pollTimer = poll

        let tick = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.updateLyricLine()
                self?.maybeRetryLyrics()
            }
        }
        RunLoop.main.add(tick, forMode: .common)
        tickTimer = tick
    }

    // MARK: - MediaRemote helper

    private func poll() {
        guard !stopped, !isPolling, let scriptPath, let dylibPath else { return }
        isPolling = true

        DispatchQueue.global(qos: .utility).async { [weak self] in
            // 原始字节层面的 "null" 判定与 JSON 解析都留在后台，主线程不再整包解析。
            let result: PollResult
            if let data = Self.runHelper(scriptPath: scriptPath, dylibPath: dylibPath), !data.isEmpty {
                if Self.isNullPayload(data) {
                    result = .absent
                } else if let snapshot = Self.parse(data) {
                    result = .snapshot(snapshot)
                } else {
                    result = .invalid
                }
            } else {
                result = .invalid
            }

            // 无论成功、null 还是失败都必须回到主线程收尾，确保 isPolling 一定复位。
            DispatchQueue.main.async {
                self?.finishPoll(result)
            }
        }
    }

    private func finishPoll(_ result: PollResult) {
        // 先无条件复位闩锁：任何完成路径都不允许把 isPolling 留在 true。
        isPolling = false
        guard !stopped else { return }

        if case .absent = result {
            failedPolls = 0
            markEmptyIfNeeded()
            return
        }

        guard case let .snapshot(snapshot) = result else {
            failedPolls += 1
            if failedPolls >= 3 { markEmptyIfNeeded(force: true) }
            return
        }

        failedPolls = 0
        emptyPolls = 0

        let title = snapshot.title
        let artist = snapshot.artist
        let album = snapshot.album
        let duration = snapshot.duration
        let elapsed = snapshot.elapsed
        let rate = snapshot.rate
        let playing = snapshot.playing
        let contentID = snapshot.contentID

        let trackKey = "\(title)|\(artist)|\(duration)"
        let trackChanged = currentTrackKey != trackKey
        if trackChanged {
            currentTrackKey = trackKey
            lyrics = nil
            lyricsTask?.cancel()
            lyricsTask = nil
            lyricsKey = nil
            // 换歌后重置负缓存退避，新歌重新从 30 秒起步。
            missRetryAt.removeAll()
            missBackoff.removeAll()
        }

        var artwork = lastArtwork
        if contentID != lastContentID || trackChanged {
            artwork = nil
            if
                let imageData = snapshot.artworkData,
                let image = NSImage(data: imageData)
            {
                artwork = image
            }
            lastContentID = contentID
            lastArtwork = artwork
        }

        let newState = NowPlayingState(
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            elapsed: elapsed,
            playbackRate: rate,
            isPlaying: playing,
            contentID: contentID,
            artwork: artwork,
            fetchedAt: Date()
        )
        state = newState

        if trackChanged {
            // 只在开启歌词且确实在播放时才抓取；暂停时仅刷新展示文本。
            if isLyricsEnabled && newState.isPlaying {
                fetchLyrics(for: newState)
            } else {
                updateLyricLine()
            }
        } else {
            updateLyricLine()
        }

        maybeRetryLyrics()
    }

    private func markEmptyIfNeeded(force: Bool = false) {
        emptyPolls += 1
        guard force || emptyPolls >= 2 else { return }
        guard state.hasTrack else { return }

        state = NowPlayingState()
        currentTrackKey = ""
        lastContentID = ""
        lastArtwork = nil
        lyrics = nil
        lyricsTask?.cancel()
        lyricsTask = nil
        lyricsKey = nil
        setLyricText("暂无歌词")
    }

    nonisolated private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let double = value as? Double { return double }
        if let int = value as? Int { return Double(int) }
        return nil
    }

    nonisolated private static func bool(_ value: Any?) -> Bool? {
        if let bool = value as? Bool { return bool }
        if let number = value as? NSNumber { return number.boolValue }
        return nil
    }

    /// 在后台把 JSON payload 解析成纯值快照；封面 base64 解码也在这里完成。
    nonisolated private static func parse(_ data: Data) -> PollSnapshot? {
        guard
            let object = try? JSONSerialization.jsonObject(with: data),
            let dictionary = object as? [String: Any],
            let title = (dictionary["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
            !title.isEmpty
        else {
            return nil
        }

        let artist = (dictionary["artist"] as? String) ?? ""
        let album = (dictionary["album"] as? String) ?? ""
        let duration = number(dictionary["duration"]) ?? 0
        let elapsed = number(dictionary["elapsedTimeNow"]) ?? number(dictionary["elapsedTime"]) ?? 0
        let rate = number(dictionary["playbackRate"]) ?? 0
        let playing = bool(dictionary["playing"]) ?? (rate > 0)
        let contentID = (dictionary["contentItemIdentifier"] as? String)
            ?? (dictionary["uniqueIdentifier"] as? String)
            ?? "\(title)|\(artist)|\(album)"
        let artworkData = (dictionary["artworkData"] as? String).flatMap { Data(base64Encoded: $0) }

        return PollSnapshot(
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            elapsed: elapsed,
            rate: rate,
            playing: playing,
            contentID: contentID,
            artworkData: artworkData
        )
    }

    /// 在原始字节上跳过前导 ASCII 空白后判断是否为字面量 "null"，
    /// 避免为整段 payload 构造 String。
    nonisolated private static func isNullPayload(_ data: Data) -> Bool {
        var index = data.startIndex
        while index < data.endIndex {
            switch data[index] {
            case 0x20, 0x09, 0x0A, 0x0D, 0x0B, 0x0C: // 空格 / 制表 / CR / LF / VT / FF
                index = data.index(after: index)
            default:
                return data[index...].starts(with: Data("null".utf8))
            }
        }
        return false
    }

    nonisolated private static func runHelper(scriptPath: String, dylibPath: String) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [scriptPath, dylibPath, "adapter_get_env"]

        // 最小环境：只保留 perl 运行所需与适配器选项，避免把启动环境中的
        // 密钥 / PERL5OPT / DYLD_* 等透传给第三方 dylib。
        process.environment = [
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "HOME": NSHomeDirectory(),
            "MEDIAREMOTEADAPTER_OPTION_now": "1"
        ]

        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }

        let pid = process.processIdentifier

        // 看门狗：4 秒后先 SIGTERM；随包 dylib 的构造器会吞掉 SIGTERM，
        // 因此 1 秒宽限后升级 SIGKILL，确保子进程一定会退出。
        let watchdog = DispatchWorkItem {
            guard process.isRunning else { return }
            process.terminate()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) {
                if process.isRunning {
                    kill(pid, SIGKILL)
                }
            }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 4, execute: watchdog)

        // 分块读取 stdout，累计超过 8 MB 即终止子进程并放弃本次结果。
        let handle = output.fileHandleForReading
        let byteCap = 8 * 1024 * 1024
        var data = Data()
        var exceededCap = false
        while true {
            guard let chunk = try? handle.read(upToCount: 64 * 1024), !chunk.isEmpty else { break }
            data.append(chunk)
            if data.count > byteCap {
                exceededCap = true
                if process.isRunning {
                    process.terminate()
                }
                break
            }
        }

        // 等待退出也有兜底：信号终止无效时强杀，避免 waitUntilExit 永久阻塞。
        let deadline = Date().addingTimeInterval(6)
        while process.isRunning, Date() < deadline {
            usleep(50_000)
        }
        if process.isRunning {
            kill(pid, SIGKILL)
        }
        process.waitUntilExit()
        watchdog.cancel()
        return exceededCap ? nil : data
    }

    /// 校验随包 helper 的 SHA-256 是否与构建时记录一致（见 build.sh）。
    nonisolated private static func verifyBundledHelper(scriptPath: String?, dylibPath: String?) -> Bool {
        guard let scriptPath, let dylibPath else { return false }
        func matches(_ path: String, _ key: String) -> Bool {
            guard let expected = Bundle.main.object(forInfoDictionaryKey: key) as? String,
                  !expected.isEmpty else { return true }
            guard let actual = sha256Hex(of: path) else { return false }
            return actual.caseInsensitiveCompare(expected) == .orderedSame
        }
        return matches(scriptPath, "MediaRemoteScriptSHA256")
            && matches(dylibPath, "MediaRemoteDylibSHA256")
    }

    nonisolated private static func sha256Hex(of path: String) -> String? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated private static func stripQuarantine(_ path: String) {
        path.withCString { filePath in
            _ = removexattr(filePath, "com.apple.quarantine", 0)
        }
    }

    // MARK: - Lyrics

    private func fetchLyrics(for state: NowPlayingState) {
        let key = makeLyricsKey(for: state)
        lyricsKey = key

        if let cached = lyricsCache[key] {
            // 命中即视为最近使用，挪到淘汰队列尾部。
            lyricsCacheOrder.removeAll { $0 == key }
            lyricsCacheOrder.append(key)
            lyrics = cached
            updateLyricLine()
            return
        }

        setLyricText("正在匹配歌词…")
        // 请求在途期间先占位，避免 0.5 秒 tick 重复触发。
        missRetryAt[key] = Date().addingTimeInterval(30)
        lyricsTask?.cancel()
        lyricsTask = Task { [weak self] in
            var fetched: Lyrics?
            for attempt in 0..<3 {
                guard !Task.isCancelled else { return }
                // 每次重试前复检播放状态：暂停后不再继续外发。
                guard let self else { return }
                guard self.state.isPlaying else {
                    if self.lyricsKey == key { self.lyricsTask = nil }
                    return
                }
                fetched = await LyricsProvider.fetch(
                    title: state.title,
                    artist: state.artist,
                    album: state.album,
                    duration: state.duration
                )
                if fetched != nil { break }
                if attempt < 2 {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                }
            }

            guard !Task.isCancelled, let self, self.lyricsKey == key else { return }
            self.lyricsTask = nil
            if let fetched {
                self.lyricsCache[key] = fetched
                self.lyricsCacheOrder.removeAll { $0 == key }
                self.lyricsCacheOrder.append(key)
                self.evictLyricsCacheIfNeeded()
                self.missRetryAt.removeValue(forKey: key)
                self.missBackoff.removeValue(forKey: key)
                self.lyrics = fetched
            } else {
                self.lyrics = nil
                // 逐次失败退避：30 秒起步、翻倍增长、300 秒封顶。
                let delay = min(self.missBackoff[key] ?? 30, 300)
                self.missBackoff[key] = min(delay * 2, 300)
                self.missRetryAt[key] = Date().addingTimeInterval(delay)
            }
            self.updateLyricLine()
        }
    }

    private func makeLyricsKey(for state: NowPlayingState) -> LyricsKey {
        LyricsKey(
            title: state.title,
            artist: state.artist,
            roundedDuration: Int(state.duration.rounded())
        )
    }

    private func evictLyricsCacheIfNeeded() {
        while lyricsCacheOrder.count > 64 {
            let oldest = lyricsCacheOrder.removeFirst()
            lyricsCache.removeValue(forKey: oldest)
        }
    }

    private func maybeRetryLyrics() {
        guard isLyricsEnabled, state.isPlaying, state.hasTrack, lyrics == nil, lyricsTask == nil else {
            return
        }
        let key = makeLyricsKey(for: state)
        if let retryAt = missRetryAt[key], Date() < retryAt { return }
        fetchLyrics(for: state)
    }

    private func updateLyricLine() {
        guard state.hasTrack else {
            setLyricText("暂无歌词")
            return
        }
        guard isLyricsEnabled else {
            setLyricText("歌词已关闭")
            return
        }
        guard let lyrics else {
            setLyricText(lyricsTask == nil ? "暂无歌词" : "正在匹配歌词…")
            return
        }
        guard !lyrics.instrumental else {
            setLyricText("纯音乐")
            return
        }

        let position = state.currentPosition
        var current: String?
        for line in lyrics.lines {
            if line.time <= position + 0.3 {
                if !line.text.isEmpty { current = line.text }
            } else {
                break
            }
        }

        if let current {
            setLyricText(current)
        } else if let first = lyrics.lines.first {
            setLyricText(position + 1 < first.time ? "♪ 前奏" : first.text)
        } else {
            setLyricText("暂无歌词")
        }
    }

    private func setLyricText(_ text: String) {
        if lyricText != text {
            lyricText = text
        }
    }
}
