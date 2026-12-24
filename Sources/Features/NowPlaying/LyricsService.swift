import Foundation

nonisolated struct LyricLine: Equatable, Sendable {
    let time: Double
    let text: String
}

nonisolated enum LyricsService {
    private static let base = URL(string: "https://lrclib.net/api")!

    /// Nil when nobody could answer, which is worth asking again.
    static func lyrics(title: String, artist: String, album: String?, duration: Double, session: URLSession = .shared) async -> [LyricLine]? {
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
        ]
        if let album, !album.isEmpty { items.append(URLQueryItem(name: "album_name", value: album)) }
        if duration > 0 { items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded())))) }

        do {
            if let record: Record = try await get("get", items, session), let lines = record.lines { return lines }
            let search: [Record]? = try await get("search", Array(items.prefix(2)), session)
            return search?.lazy.compactMap(\.lines).first ?? []
        } catch {
            return nil
        }
    }

    static func parse(_ lrc: String) -> [LyricLine] {
        lrc.split(separator: "\n").flatMap { line -> [LyricLine] in
            var rest = line[...]
            var times: [Double] = []
            // A line sung several times has several stamps.
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let stamp = rest[rest.index(after: rest.startIndex)..<close].split(separator: ":")
                guard stamp.count == 2, let minutes = Double(stamp[0]), let seconds = Double(stamp[1]) else { break }
                times.append(minutes * 60 + seconds)
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            return times.map { LyricLine(time: $0, text: text) }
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

    private static func get<T: Decodable>(_ path: String, _ items: [URLQueryItem], _ session: URLSession) async throws -> T? {
        var components = URLComponents(url: base.appending(path: path), resolvingAgainstBaseURL: false)!
        components.queryItems = items
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("Nesos/0.1", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }
        guard status == 200 else { throw URLError(.badServerResponse) }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
