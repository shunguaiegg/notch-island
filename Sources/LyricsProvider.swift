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

    private static let timeTag = try! NSRegularExpression(
        pattern: #"\[(\d{1,3}):([0-5]?\d)(?:[.:](\d{1,3}))?\]"#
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

        guard !title.isEmpty else { return nil }

        if let response = await exactLookup(title: title, artist: artist, album: album, duration: duration),
           let lyrics = makeLyrics(from: response, fallbackDuration: duration) {
            return lyrics
        }

        // 精确接口失败时稍等再搜索，避免连发请求触发限流。
        try? await Task.sleep(nanoseconds: 350_000_000)

        let query = artist.isEmpty ? title : "\(title) \(artist)"
        guard let results = await search(query: query) else { return nil }

        let sorted = results.sorted { lhs, rhs in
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
        request.setValue("DynamicIsland/1.2 (macOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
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
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !rawLines.isEmpty else { return nil }

        let duration = max(response.duration ?? fallbackDuration, Double(rawLines.count) * 3)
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

        for rawLine in raw.components(separatedBy: .newlines) {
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

                result.append(LyricLine(time: minutes * 60 + seconds + fraction, text: text))
            }
        }

        return result.sorted { $0.time < $1.time }
    }
}
