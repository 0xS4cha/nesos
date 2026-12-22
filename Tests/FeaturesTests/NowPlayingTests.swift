import AppKit
@testable import FeatureNowPlaying
import Foundation
import Testing

@MainActor
struct NowPlayingTests {
    private func snapshot(_ title: String, artwork: String?, elapsed: Double = 10, playing: Bool = true) -> NowPlayingSnapshot {
        NowPlayingSnapshot(
            pid: 0, playing: playing, title: title, artist: nil, album: nil, duration: 200, elapsed: elapsed, rate: 1,
            timestamp: Date.now.timeIntervalSince1970, artwork: artwork
        )
    }

    @Test func anUpdateWithoutArtworkDoesNotFlash() throws {
        let model = NowPlayingModel(), artwork = try MotionArtwork.png().base64EncodedString()
        model.apply(snapshot("One", artwork: artwork))
        let color = try #require(model.artworkColor)
        model.apply(snapshot("One", artwork: nil))
        #expect(model.artworkColor == color && model.artwork != nil)
        model.dropStaleArtwork()
        #expect(model.artwork != nil, "the same track keeps its artwork")
    }

    @Test func theArtworkOfTheTrackBeforeWaitsThenGoes() throws {
        let model = NowPlayingModel(), artwork = try MotionArtwork.png().base64EncodedString()
        model.apply(snapshot("One", artwork: artwork))
        model.apply(snapshot("Two", artwork: nil))
        #expect(model.artwork != nil)
        model.apply(snapshot("Two", artwork: nil))
        #expect(model.isArtworkStale)
        model.dropStaleArtwork()
        #expect(model.artwork == nil && model.artworkColor == nil)
        model.apply(snapshot("Three", artwork: artwork))
        #expect(model.artwork != nil && !model.isArtworkStale)
    }

    @Test func onlyAJumpRestartsTheRing() {
        let model = NowPlayingModel()
        model.apply(snapshot("One", artwork: nil, elapsed: 10))
        let start = model.anchorDate
        model.apply(snapshot("One", artwork: nil, elapsed: 10.2))
        #expect(model.anchorDate == start && model.anchorElapsed == 10)
        model.apply(snapshot("One", artwork: nil, elapsed: 60))
        #expect(model.anchorElapsed == 60)
        model.apply(snapshot("One", artwork: nil, elapsed: 60, playing: false))
        #expect(!model.isPlaying && abs(model.elapsed(at: .now) - 60) < 0.5)
    }
}
