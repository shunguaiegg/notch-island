import AppKit
import Combine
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
    var bundleID: String = ""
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

/// 通过随 App 打包的 MediaRemote 适配器读取系统“正在播放”信息。
/// 适配器由 /usr/bin/perl 加载，每 1.2 秒读取一次。
@MainActor
final class NowPlayingService: ObservableObject {

    @Published private(set) var state = NowPlayingState()
    @Published private(set) var lyricText = "暂无歌词"
    @Published private(set) var isAvailable = true

    var isLyricsEnabled = true {
        didSet {
            guard oldValue != isLyricsEnabled else { return }
            if isLyricsEnabled {
                if state.hasTrack, lyrics == nil {
                    fetchLyrics(for: state)
                }
                updateLyricLine()
            } else {
                lyricsTask?.cancel()
                lyricsTask = nil
                lyrics = nil
                lyricsKey = ""
                setLyricText("歌词已关闭")
            }
        }
    }

    private let scriptPath: String?
    private let dylibPath: String?

    private var pollTimer: Timer?
    private var tickTimer: Timer?
    private var isPolling = false
    private var emptyPolls = 0
    private var failedPolls = 0

    private var lyrics: Lyrics?
    private var lyricsTask: Task<Void, Never>?
    private var lyricsKey = ""
    private var lyricsCache: [String: Lyrics] = [:]
    private var nextLyricsRetry = Date.distantPast
    private var currentTrackKey = ""
    private var lastContentID = ""
    private var lastArtwork: NSImage?

    init() {
        scriptPath = Bundle.main.url(forResource: "mediaremote-mini", withExtension: "pl")?.path
        dylibPath = Bundle.main.url(forResource: "MediaRemoteMini", withExtension: "dylib")?.path
        isAvailable = scriptPath != nil && dylibPath != nil

        startTimers()
        if isAvailable {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.poll()
            }
        }
    }

    func stop() {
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
        let poll = Timer(
            timeInterval: 1.2,
            target: self,
            selector: #selector(pollTimerFired),
            userInfo: nil,
            repeats: true
        )
        RunLoop.main.add(poll, forMode: .common)
        pollTimer = poll

        let tick = Timer(
            timeInterval: 0.5,
            target: self,
            selector: #selector(tickTimerFired),
            userInfo: nil,
            repeats: true
        )
        RunLoop.main.add(tick, forMode: .common)
        tickTimer = tick
    }

    @objc private func pollTimerFired() {
        poll()
    }

    @objc private func tickTimerFired() {
        updateLyricLine()
        maybeRetryLyrics()
    }

    // MARK: - MediaRemote helper

    private func poll() {
        guard !isPolling, let scriptPath, let dylibPath else { return }
        isPolling = true

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let data = Self.runHelper(scriptPath: scriptPath, dylibPath: dylibPath)
            DispatchQueue.main.async {
                self?.finishPoll(data)
            }
        }
    }

    private func finishPoll(_ data: Data?) {
        isPolling = false

        guard let data, !data.isEmpty else {
            failedPolls += 1
            if failedPolls >= 3 { markEmptyIfNeeded(force: true) }
            return
        }

        let trimmed = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "null" {
            failedPolls = 0
            markEmptyIfNeeded()
            return
        }

        guard
            let object = try? JSONSerialization.jsonObject(with: data),
            let dictionary = object as? [String: Any],
            let title = (dictionary["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
            !title.isEmpty
        else {
            failedPolls += 1
            if failedPolls >= 3 { markEmptyIfNeeded(force: true) }
            return
        }

        failedPolls = 0
        emptyPolls = 0

        let artist = (dictionary["artist"] as? String) ?? ""
        let album = (dictionary["album"] as? String) ?? ""
        let duration = number(dictionary["duration"]) ?? 0
        let elapsed = number(dictionary["elapsedTimeNow"]) ?? number(dictionary["elapsedTime"]) ?? 0
        let rate = number(dictionary["playbackRate"]) ?? 0
        let playing = bool(dictionary["playing"]) ?? (rate > 0)
        let contentID = (dictionary["contentItemIdentifier"] as? String)
            ?? (dictionary["uniqueIdentifier"] as? String)
            ?? "\(title)|\(artist)|\(album)"

        let trackChanged = currentTrackKey != "\(title)|\(artist)|\(duration)"
        if trackChanged {
            currentTrackKey = "\(title)|\(artist)|\(duration)"
            lyrics = nil
            lyricsTask?.cancel()
            lyricsTask = nil
            lyricsKey = ""
            nextLyricsRetry = .distantPast
        }

        var artwork = lastArtwork
        if contentID != lastContentID || trackChanged {
            artwork = nil
            if
                let base64 = dictionary["artworkData"] as? String,
                let imageData = Data(base64Encoded: base64),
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
            bundleID: (dictionary["bundleIdentifier"] as? String) ?? "",
            artwork: artwork,
            fetchedAt: Date()
        )
        state = newState

        if trackChanged {
            if isLyricsEnabled {
                fetchLyrics(for: newState)
            } else {
                setLyricText("歌词已关闭")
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
        lyricsKey = ""
        setLyricText("暂无歌词")
    }

    private func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let double = value as? Double { return double }
        if let int = value as? Int { return Double(int) }
        return nil
    }

    private func bool(_ value: Any?) -> Bool? {
        if let bool = value as? Bool { return bool }
        if let number = value as? NSNumber { return number.boolValue }
        return nil
    }

    nonisolated private static func runHelper(scriptPath: String, dylibPath: String) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [scriptPath, dylibPath, "adapter_get_env"]

        var environment = ProcessInfo.processInfo.environment
        environment["MEDIAREMOTEADAPTER_OPTION_now"] = "1"
        process.environment = environment

        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }

        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return data
    }

    // MARK: - Lyrics

    private func fetchLyrics(for state: NowPlayingState) {
        let key = "\(state.title)|\(state.artist)|\(Int(state.duration.rounded()))"
        lyricsKey = key

        if let cached = lyricsCache[key] {
            lyrics = cached
            updateLyricLine()
            return
        }

        setLyricText("正在匹配歌词…")
        nextLyricsRetry = Date().addingTimeInterval(30)
        lyricsTask?.cancel()
        lyricsTask = Task { [weak self] in
            var fetched: Lyrics?
            for attempt in 0..<3 {
                guard !Task.isCancelled else { return }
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
                self.lyrics = fetched
                self.nextLyricsRetry = .distantFuture
            } else {
                self.lyrics = nil
                self.nextLyricsRetry = Date().addingTimeInterval(30)
            }
            self.updateLyricLine()
        }
    }

    private func maybeRetryLyrics() {
        guard isLyricsEnabled, state.hasTrack, lyrics == nil, lyricsTask == nil else { return }
        guard Date() >= nextLyricsRetry else { return }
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
