import Foundation

struct LyricLine: Equatable {
    let time: TimeInterval
    let text: String
}

struct Lyrics: Equatable {
    let lines: [LyricLine]
    let instrumental: Bool
}

enum LyricsProvider {

    private struct Response: Decodable {
        let trackName: String?
        let artistName: String?
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    /// 只放行 lrclib.net 的重定向，其余一律取消，避免查询被劫持到第三方。
    private final class RedirectGuard: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping (URLRequest?) -> Void
        ) {
            let url = request.url
            let host = url?.host?.lowercased()
            let scheme = url?.scheme?.lowercased()
            let port = url?.port
            // 只放行 https 且为默认端口的 lrclib.net，避免降级或异常端口。
            if host == "lrclib.net", scheme == "https", port == nil || port == 443 {
                completionHandler(request)
            } else {
                completionHandler(nil)
            }
        }
    }

    /// ephemeral 会话并关闭 URLCache：查询 URL（歌名 / 歌手）不会写入本地缓存。
    /// 刻意不做证书固定：lrclib.net 证书轮换频繁，固定会导致更新后歌词失效；
    /// 依赖系统 TLS 信任链（已在 README 隐私说明中披露）。
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 15
        return URLSession(configuration: configuration, delegate: RedirectGuard(), delegateQueue: nil)
    }()

    private static var userAgent: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.4.0"
        return "DynamicIsland/\(version) (macOS)"
    }

    private static let timeTag = try! NSRegularExpression(
        pattern: #"\[(\d{1,3}):([0-5]?\d)(?:[.:](\d{1,3}))?\]"#
    )

    /// LRC 全局 [offset:±毫秒] 标记。
    private static let offsetTag = try! NSRegularExpression(
        pattern: #"\[offset:\s*([+-]?\d+)\s*\]"#
    )

    static func fetch(
        title: String,
        artist: String,
        album: String,
        duration: TimeInterval
    ) async -> Lyrics? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let album = album.trimmingCharacters(in: .whitespacesAndNewlines)
        // 时长先收敛到有限区间，避免 NaN / 无穷进入请求参数与行时间计算。
        let duration = duration.isFinite ? min(max(duration, 0), 86_400) : 0

        guard !title.isEmpty else { return nil }

        if let response = await exactLookup(title: title, artist: artist, album: album, duration: duration),
           let lyrics = makeLyrics(from: response, fallbackDuration: duration) {
            return lyrics
        }

        // 精确接口失败时稍等再搜索，避免连发请求触发限流；任务被取消则立即放弃。
        do {
            try await Task.sleep(nanoseconds: 350_000_000)
        } catch {
            return nil
        }
        guard !Task.isCancelled else { return nil }

        let query = artist.isEmpty ? title : "\(title) \(artist)"
        guard let results = await search(query: query) else { return nil }

        let sorted = results.prefix(20).sorted { lhs, rhs in
            let lhsSynced = !(lhs.syncedLyrics ?? "").isEmpty
            let rhsSynced = !(rhs.syncedLyrics ?? "").isEmpty
            if lhsSynced != rhsSynced { return lhsSynced }
            let lhsDelta = abs((lhs.duration ?? 0) - duration)
            let rhsDelta = abs((rhs.duration ?? 0) - duration)
            return lhsDelta < rhsDelta
        }

        for response in sorted {
            if let lyrics = makeLyrics(from: response, fallbackDuration: duration) {
                return lyrics
            }
        }
        return nil
    }

    // MARK: - Requests

    private static func exactLookup(
        title: String,
        artist: String,
        album: String,
        duration: TimeInterval
    ) async -> Response? {
        var components = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if !album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: album))
        }
        if duration > 0 {
            items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded()))))
        }
        components?.queryItems = items
        guard let url = components?.url else { return nil }
        return await decode(Response.self, from: url)
    }

    private static func search(query: String) async -> [Response]? {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = components?.url else { return nil }
        return await decode([Response].self, from: url)
    }

    private static func decode<T: Decodable>(_ type: T.Type, from url: URL) async -> T? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            return try JSONDecoder().decode(type, from: data)
        } catch {
            return nil
        }
    }

    // MARK: - Parsing

    private static func makeLyrics(from response: Response, fallbackDuration: TimeInterval) -> Lyrics? {
        if response.instrumental == true {
            return Lyrics(lines: [], instrumental: true)
        }

        if let synced = response.syncedLyrics, !synced.isEmpty {
            let lines = parseSynced(synced)
            if !lines.isEmpty {
                return Lyrics(lines: lines, instrumental: false)
            }
        }

        guard let plain = response.plainLyrics else { return nil }
        let rawLines = plain
            .components(separatedBy: .newlines)
            .prefix(2000)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !rawLines.isEmpty else { return nil }

        // 服务端返回的 duration 可能缺失 / 非法，先收敛到有限区间再参与行时间计算。
        var networkDuration = fallbackDuration
        if let reported = response.duration, reported.isFinite {
            networkDuration = min(max(reported, 0), 86_400)
        }

        let duration = max(networkDuration, Double(rawLines.count) * 3)
        let start = max(2, duration * 0.05)
        let end = max(start + 1, duration * 0.92)
        let step = rawLines.count > 1 ? (end - start) / Double(rawLines.count - 1) : 0

        let lines = rawLines.enumerated().map { index, text in
            LyricLine(time: start + Double(index) * step, text: text)
        }
        return Lyrics(lines: lines, instrumental: false)
    }

    private static func parseSynced(_ raw: String) -> [LyricLine] {
        var result: [LyricLine] = []
        // 每个响应只解析一次全局偏移，再按秒应用到每一行时间。
        let offset = offsetSeconds(in: raw)

        // 行数上限：防止异常/恶意响应造成无界解析。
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
                if result.count >= 2000 { break outer }
            }
        }

        return result.sorted { $0.time < $1.time }
    }

    /// 解析 LRC 全局 [offset:±毫秒] 标记，返回偏移秒数；缺失或非法时为 0。
    private static func offsetSeconds(in raw: String) -> TimeInterval {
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
