import AppKit
@testable import FeatureNowPlaying
import NesosKit
import SwiftUI
import Testing

@MainActor
struct PlayerViewTests {
    private func snapshot(playing: Bool, duration: Double = 9382) -> NowPlayingSnapshot {
        NowPlayingSnapshot(pid: 0, playing: playing, title: "One", artist: nil, album: nil, duration: duration, elapsed: 472, rate: 1,
                           timestamp: Date.now.timeIntervalSince1970, artwork: nil)
    }

    private func layers(in view: NSView) -> [CALayer] {
        let own = view is LayerMotionView ? view.layer?.sublayers ?? [] : []
        return own + view.subviews.flatMap(layers)
    }

    @Test func theBarsOfTheClosedIslandStopWithTheVideo() async throws {
        let island = IslandController(), feature = NowPlayingFeature()
        let context = IslandContext(featureID: "nowplaying", sink: island)
        feature.receive(snapshot(playing: true), in: context)
        let bars = try #require(island.current?.activity.trailing)
        // The Macs that run the tests can have Reduce Motion on.
        let host = NSHostingView(rootView: bars.frame(width: 60, height: 32).environment(\._accessibilityReduceMotion, false))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 60, height: 32), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        #expect(layers(in: host).contains { $0.animation(forKey: "beat") != nil })
        feature.receive(snapshot(playing: false), in: context)
        try await Task.sleep(for: .milliseconds(200))
        host.layoutSubtreeIfNeeded()
        #expect(layers(in: host).count == 5)
        #expect(layers(in: host).allSatisfy { $0.animation(forKey: "beat") == nil })
        feature.end()
    }

    @Test func theBarsStandStillWithReduceMotion() async throws {
        let bars = Equalizer(isPlaying: true, tint: .white).environment(\._accessibilityReduceMotion, true)
        let host = NSHostingView(rootView: bars.frame(width: 60, height: 32))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 60, height: 32), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        let drawn = layers(in: host)
        #expect(drawn.count == 5)
        #expect(drawn.allSatisfy { $0.animation(forKey: "beat") == nil })
        #expect(Set(drawn.map(\.bounds.height)).count > 1)
    }

    @Test func aLongVideoKeepsItsTimeOnOneLine() {
        func height(_ duration: Double) -> CGFloat {
            let model = NowPlayingModel()
            model.apply(snapshot(playing: false, duration: duration))
            return NSHostingView(rootView: Timeline(model: model, tint: .white) { _ in }.frame(width: 430)).fittingSize.height
        }
        #expect(height(9382) == height(200))
    }
}
