@testable import FeatureNowPlaying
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
}
