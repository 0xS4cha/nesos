import AppKit
@testable import NesosKit
@testable import NesosUI
import SwiftUI
import Testing

/// The closed island in a real window, off screen: these depend on what SwiftUI does with a view that leaves.
@MainActor
struct ClosedIslandTests {
    private let controller = IslandController()
    private let geometry = NotchGeometry(notchSize: CGSize(width: 185, height: 32), hasNotch: true, isFloating: false)

    private func window() -> NSWindow {
        let host = FeatureHost(sink: controller, features: [], defaults: MemoryDefaults())
        let frame = CGRect(origin: CGPoint(x: -8000, y: -8000), size: IslandLayout.canvasSize(in: geometry))
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // The machine that checks pull requests has Reduce Motion on, where the bubble only fades.
        window.contentView = NSHostingView(rootView: IslandRootView(controller: controller, host: host, geometry: geometry)
            .environment(\._accessibilityReduceMotion, false))
        window.orderFrontRegardless()
        return window
    }

    private func level(_ value: Double) -> IslandActivity { .level(value: value, systemImage: "sun.max.fill") }

    @Test func aLevelThatComesBackWhileItLeavesKeepsItsWidth() async throws {
        let window = window()
        defer { window.close() }
        controller.present(level(0.5), from: "brightness")
        try await Task.sleep(for: .milliseconds(700))
        let width = controller.slotWidth
        #expect(width > IslandLayout.compactSlotWidth)
        controller.dismissAll(from: "brightness")
        try await Task.sleep(for: .milliseconds(150))
        controller.present(level(0.52), from: "brightness")
        try await Task.sleep(for: .milliseconds(500))
        #expect(controller.slotWidth == width)
    }

    /// Read from the picture: not every macOS reports where a view that leaves is.
    @Test func theBubbleGoesBackInsideTheShrinkingIsland() async throws {
        let window = window()
        defer { window.close() }
        let player = IslandActivity(key: "track", compactWidth: 44) { Text("L") } trailing: { Text("R") }
        controller.present(player, from: "player")
        controller.present(level(0.5), from: "brightness")
        try await Task.sleep(for: .milliseconds(1000))
        #expect(try blackBeside(window) > 20, "the bubble waits beside the island")
        controller.dismissAll(from: "brightness")
        let start = ContinuousClock.now
        try await Task.sleep(for: .milliseconds(450))
        var pictures = 0
        while ContinuousClock.now - start < .milliseconds(800) {
            let black = try blackBeside(window)
            #expect(black == 0, "\(black) points of the bubble are still outside after \(ContinuousClock.now - start)")
            pictures += 1
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(pictures > 0)
    }

    /// How many points are black on the line through the middle of the bubble, right of the closed island.
    private func blackBeside(_ window: NSWindow) throws -> Int {
        let view = try #require(window.contentView)
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        let scale = CGFloat(picture.pixelsWide) / view.bounds.width
        let edge = view.bounds.midX + IslandLayout.size(for: .compact, in: geometry, slotWidth: controller.slotWidth).width / 2
        return stride(from: edge + 2, to: edge + 60, by: 1).count { x in
            (picture.colorAt(x: Int(x * scale), y: Int(geometry.barHeight / 2 * scale))?.alphaComponent ?? 0) > 0.5
        }
    }
}
