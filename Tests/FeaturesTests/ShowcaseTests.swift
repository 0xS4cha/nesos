import AppKit
@testable import FeatureGitHub
@testable import FeatureNowPlaying
@testable import FeatureStats
@testable import FeatureWidgets
@testable import NesosKit
@testable import NesosUI
import SwiftUI
import Testing

/// Pictures of the real views, to compare two versions: `NESOS_SHOWCASE=<folder> swift test --filter ShowcaseTests`.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NESOS_SHOWCASE"] != nil))
struct ShowcaseTests {
    let output = URL(filePath: ProcessInfo.processInfo.environment["NESOS_SHOWCASE"] ?? "/dev/null")

    static let before = #"""
    {"title":"Crypto","icon":"bitcoinsign.circle.fill","color":"orange","value":"64 250","caption":"Bitcoin, 7 derniers jours",
     "chart":[601,609,604,612,620,617,624,621,615,619,628,633,629,630,626,634,639,635,641,642],
     "rows":[{"label":"Bitcoin","value":"64 250","color":"green","icon":"arrow.up.right"},{"label":"Ethereum","value":"3 120","color":"red","icon":"arrow.down.right"},{"label":"Solana","value":"148","color":"green","icon":"arrow.up.right"}],
     "buttons":[{"title":"CoinGecko","url":"https://www.coingecko.com"}]}
    """#
    static let after = #"""
    {"title":"Crypto","icon":"bitcoinsign.circle.fill","color":"orange","value":"58 913","caption":"Bitcoin, 7 derniers jours",
     "chart":[642,630,635,622,610,615,601,590,596,585,570,578,566,560,571,580,575,583,592,589],
     "rows":[{"label":"Solana","value":"163","color":"green","icon":"arrow.up.right"},{"label":"Bitcoin","value":"58 913","color":"red","icon":"arrow.down.right"},{"label":"Cardano","value":"0,71","color":"green","icon":"arrow.up.right"}],
     "buttons":[{"title":"CoinGecko","url":"https://www.coingecko.com"}]}
    """#

    @Test func corners() async throws {
        let geometry = Stage.geometry
        let size = CGSize(width: 300, height: 150)
        let shape = IslandShape(topRadius: IslandLayout.flare, bottomRadius: IslandLayout.bottomRadius(for: .expanded, in: geometry), isFloating: false)
        try await still("corners", size: CGSize(width: 340, height: 180)) {
            shape.fill(.black).frame(width: size.width, height: size.height).frame(maxHeight: .infinity, alignment: .top)
        }
    }

    @Test func pages() async throws {
        let content = try WidgetContent.read(Data(Self.before.utf8))
        try await still("widget") { island { WidgetFace(content: content, name: "Crypto", refresh: {}, settings: {}) } }
        try await still("loading") { island { WidgetFace(content: nil, isRunning: true, name: "Crypto", refresh: {}, settings: {}) } }
        try await still("contrast") {
            island { WidgetFace(content: content, name: "Crypto", refresh: {}, settings: {}) }.environment(\._colorSchemeContrast, .increased)
        }
        try await still("card", size: CGSize(width: 640, height: 150)) {
            island(height: 74) {
                ActivityCard(Text(verbatim: "Point d’équipe")) { CardIcon(systemImage: "calendar", tint: .red) } detail: {
                    Text(verbatim: "Dans 10 min · Visio")
                } actions: {
                    CardButton("Later") {}
                    CardButton("Join", tint: .green) {}
                    RoundButton(systemImage: "xmark", help: "Dismiss") {}
                }
            }
        }
        try await still("tiles", size: CGSize(width: 640, height: 150)) {
            island(height: 74) {
                HStack(spacing: 8) {
                    WidgetTile(content: content, name: "Crypto", size: .wide)
                    WidgetTile(content: nil, name: "Météo", size: .small)
                }
            }
        }
    }

    @Test func refresh() async throws {
        let stage = Refreshing(content: try WidgetContent.read(Data(Self.before.utf8)))
        let window = host(CGSize(width: 640, height: 260)) { RefreshingView(stage: stage) }
        try await Task.sleep(for: .milliseconds(500))
        try save(window, "refresh-0")
        stage.content = try WidgetContent.read(Data(Self.after.utf8))
        let start = ContinuousClock.now
        for (index, time) in [60, 140, 240, 700].enumerated() {
            try await Task.sleep(until: start + .milliseconds(time), clock: .continuous)
            try save(window, "refresh-\(index + 1)")
        }
        window.close()
    }

    @Test func equalizer() async throws {
        let view = HStack { Equalizer(isPlaying: true, tint: .pink, height: 22) }.environment(\._accessibilityReduceMotion, true)
        let window = host(CGSize(width: 60, height: 40)) { view }
        try await Task.sleep(for: .milliseconds(300))
        func moving(_ view: NSView) -> Bool {
            (view.layer?.sublayers ?? []).contains { $0.animation(forKey: "beat") != nil } || view.subviews.contains(where: moving)
        }
        let isMoving = moving(try #require(window.contentView))
        try Data("moves with Reduce Motion: \(isMoving)\n".utf8).write(to: output.appending(path: "equalizer.txt"))
        window.close()
    }

    private func island(height: CGFloat = 170, @ViewBuilder _ content: () -> some View) -> some View {
        ShowcaseIsland(height: height, content: content())
    }

    private func host(_ size: CGSize, @ViewBuilder _ view: () -> some View) -> NSWindow {
        let root = view()
            .frame(width: size.width, height: size.height, alignment: .top)
            .background(LinearGradient(colors: [Color(white: 0.93), Color(white: 0.8)], startPoint: .top, endPoint: .bottom))
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -8000, y: -8000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: root)
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()
        return window
    }

    private func still(_ name: String, size: CGSize = CGSize(width: 640, height: 260), @ViewBuilder _ view: () -> some View) async throws {
        let window = host(size, view)
        try await Task.sleep(for: .milliseconds(400))
        try save(window, name)
        window.close()
    }

    private func save(_ window: NSWindow, _ name: String) throws {
        let view = try #require(window.contentView)
        let scale = 3
        let picture = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * scale, pixelsHigh: Int(view.bounds.height) * scale, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        picture.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: picture)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try #require(picture.representation(using: .png, properties: [:])).write(to: output.appending(path: "\(name).png"))
    }
}

private struct ShowcaseIsland<Content: View>: View {
    let height: CGFloat
    let content: Content

    var body: some View {
        let shape = IslandShape(topRadius: IslandLayout.flare, bottomRadius: 32, isFloating: false)
        content
            .padding(.horizontal, 26)
            .frame(width: 560, height: height)
            .padding(.top, 33)
            .padding(.bottom, 18)
            .foregroundStyle(.white)
            .fontDesign(.rounded)
            .background(shape.fill(.black))
            .environment(\.colorScheme, .dark)
    }
}

@MainActor
@Observable
private final class Refreshing {
    var content: WidgetContent
    init(content: WidgetContent) { self.content = content }
}

private struct RefreshingView: View {
    let stage: Refreshing
    var body: some View {
        ShowcaseIsland(height: 170, content: WidgetFace(content: stage.content, name: "Crypto", refresh: {}, settings: {}))
    }
}
