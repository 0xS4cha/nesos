import Foundation

nonisolated struct LyricLine: Equatable, Sendable {
    let time: Double
    let text: String
}

nonisolated enum LyricsService {
    private static let base = URL(string: "https://lrclib.net/api")!

    static func lyrics(title: String, artist: String, album: String?, duration: Double) async -> [LyricLine]? {
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
        ]
        if let album, !album.isEmpty { items.append(URLQueryItem(name: "album_name", value: album)) }
        if duration > 0 { items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded())))) }

        if let record: Record = await get("get", items), let lines = record.lines {
            return lines
        }
        let search: [Record]? = await get("search", Array(items.prefix(2)))
        return search?.lazy.compactMap(\.lines).first
    }

    static func parse(_ lrc: String) -> [LyricLine] {
        lrc.split(separator: "\n").compactMap { line -> LyricLine? in
            guard line.hasPrefix("["), let close = line.firstIndex(of: "]") else { return nil }
            let stamp = line[line.index(after: line.startIndex)..<close].split(separator: ":")
            guard stamp.count == 2, let minutes = Double(stamp[0]), let seconds = Double(stamp[1]) else { return nil }
            let text = line[line.index(after: close)...].trimmingCharacters(in: .whitespaces)
            return LyricLine(time: minutes * 60 + seconds, text: text)
        }
        .sorted { $0.time < $1.time }
    }

    private struct Record: Decodable {
        let syncedLyrics: String?
        var lines: [LyricLine]? {
            guard let syncedLyrics, !syncedLyrics.isEmpty else { return nil }
            let lines = LyricsService.parse(syncedLyrics)
            return lines.isEmpty ? nil : lines
        }
    }

    private static func get<T: Decodable>(_ path: String, _ items: [URLQueryItem]) async -> T? {
        var components = URLComponents(url: base.appending(path: path), resolvingAgainstBaseURL: false)!
        components.queryItems = items
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("Nesos/0.1", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
