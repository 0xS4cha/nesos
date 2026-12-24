@testable import FeatureNowPlaying
import Foundation
import Testing

struct LyricsTests {
    @Test func parsesTimestampsAndText() {
        let lines = LyricsService.parse("""
        [00:27.39]I been tryna call
        [01:02.5] Second line
        [ar:ignored metadata]
        not a lyric
        """)
        #expect(lines == [
            LyricLine(time: 27.39, text: "I been tryna call"),
            LyricLine(time: 62.5, text: "Second line"),
        ])
    }

    @Test func sortsOutOfOrderLines() {
        let lines = LyricsService.parse("[00:10.00]b\n[00:05.00]a")
        #expect(lines.map(\.text) == ["a", "b"])
    }

    @Test func aLineCanBeSungSeveralTimes() {
        let lines = LyricsService.parse("[00:12.00][01:15.50] Chorus\n[00:20.00]Verse")
        #expect(lines == [LyricLine(time: 12, text: "Chorus"), LyricLine(time: 20, text: "Verse"), LyricLine(time: 75.5, text: "Chorus")])
    }

    @Test func noNetworkIsNotNoLyrics() async {
        #expect(await LyricsService.lyrics(title: "a", artist: "b", album: nil, duration: 0, session: Stub.session(nil)) == nil)
        #expect(await LyricsService.lyrics(title: "a", artist: "b", album: nil, duration: 0, session: Stub.session(404)) == [])
        #expect(await LyricsService.lyrics(title: "a", artist: "b", album: nil, duration: 0, session: Stub.session(503)) == nil)
    }
}

/// Answers every request with this status, or not at all.
private nonisolated final class Stub: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) private static var status: Int?

    static func session(_ status: Int?) -> URLSession {
        Self.status = status
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Stub.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let status = Self.status, let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
