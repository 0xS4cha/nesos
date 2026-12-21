import AppKit
import FeatureTimer
@testable import FeatureNowPlaying
import NesosKit
@testable import NesosUI
import SwiftUI
import Testing

@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NESOS_SCREENSHOTS"] != nil))
struct ScreenshotTests {
    let output = URL(filePath: ProcessInfo.processInfo.environment["NESOS_SCREENSHOTS"] ?? "/dev/null")
    let geometry = NotchGeometry(notchSize: CGSize(width: 185, height: 33), hasNotch: true, isFloating: false)

    @Test func compact() async throws {
        let controller = IslandController()
        controller.present(try nowPlaying(), from: "nowplaying")
        try await render(controller: controller, host: FeatureHost(sink: controller, features: []), height: 70, name: "compact")
    }

    @Test func player() async throws {
        let controller = IslandController()
        controller.present(try nowPlaying(), from: "nowplaying")
        controller.expand()
        try await render(controller: controller, host: FeatureHost(sink: controller, features: [TimerFeature()]), height: 240, name: "player")
    }


    private func nowPlaying() throws -> IslandActivity {
        let model = NowPlayingModel()
        model.apply(NowPlayingSnapshot(
            pid: 0, playing: true, title: "Night Drive", artist: "Ines & Leo", album: nil,
            duration: 214, elapsed: 83, rate: 1, timestamp: Date.now.timeIntervalSince1970,
            artwork: try artwork().base64EncodedString()
        ))
        let tint = model.artworkColor ?? .pink
        return IslandActivity(key: "track", priority: .normal, accent: tint) {
            Artwork(model: model, size: 22)
        } trailing: {
            Equalizer(isPlaying: true, tint: tint, height: 14)
        } expanded: {
            PlayerView(model: model, tint: tint, send: { _ in }, seek: { _ in })
        }
    }

    private func artwork() throws -> Data {
        let image = NSImage(size: CGSize(width: 300, height: 300), flipped: false) { rect in
            NSGradient(colors: [NSColor(red: 1, green: 0.42, blue: 0.55, alpha: 1), NSColor(red: 0.45, green: 0.3, blue: 1, alpha: 1)])!
                .draw(in: rect, angle: -45)
            NSColor(white: 1, alpha: 0.9).setFill()
            NSBezierPath(ovalIn: CGRect(x: 95, y: 120, width: 110, height: 110)).fill()
            NSColor(white: 0, alpha: 0.25).setFill()
            NSBezierPath(rect: CGRect(x: 0, y: 0, width: 300, height: 90)).fill()
            return true
        }
        let rep = NSBitmapImageRep(data: try #require(image.tiffRepresentation))
        return try #require(rep?.representation(using: .png, properties: [:]))
    }

    private func render(controller: IslandController, host: FeatureHost, height: CGFloat, name: String) async throws {
        let size = CGSize(width: 640, height: height)
        let content = ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.2, green: 0.22, blue: 0.32), Color(red: 0.36, green: 0.3, blue: 0.42)],
                           startPoint: .top, endPoint: .bottom)
            Color.black.opacity(0.35).frame(height: geometry.notchSize.height)
            IslandRootView(controller: controller, host: host, geometry: geometry)
        }
        .frame(width: size.width, height: size.height)

        host.startEnabled()
        let view = NSHostingView(rootView: content)
        view.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.setFrameOrigin(CGPoint(x: -10_000, y: -10_000))
        window.orderFrontRegardless()
        try await Task.sleep(for: .seconds(1.5))
        view.layoutSubtreeIfNeeded()

        let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try #require(rep.representation(using: .png, properties: [:])).write(to: output.appending(path: "\(name).png"))
        window.close()
        host.stopAll()
    }
}
