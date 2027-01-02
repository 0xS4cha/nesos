import AppKit
@testable import NesosKit
@testable import NesosUI
import SwiftUI
import Testing

/// The closed island in a real window, off screen: these depend on what SwiftUI does with a view that leaves.
@MainActor
struct ClosedIslandTests {
    private let controller = IslandController()

    private func window() -> NSWindow {
        let geometry = NotchGeometry(notchSize: CGSize(width: 185, height: 32), hasNotch: true, isFloating: false)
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

    @Test func theBubbleGoesBackInsideTheShrinkingIsland() async throws {
        let place = Place()
        let window = window()
        defer { window.close() }
        let player = IslandActivity(key: "track", compactWidth: 44) { Text("L") } trailing: { Text("R") }
            .bubble {
                Color.orange.frame(width: 18, height: 18)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { place.x = $0 }
            }
        controller.present(player, from: "player")
        controller.present(level(0.5), from: "brightness")
        try await Task.sleep(for: .milliseconds(1000))
        let outside = place.x
        controller.dismissAll(from: "brightness")
        try await Task.sleep(for: .milliseconds(1200))
        let edge = try #require(window.contentView).bounds.midX
            + IslandLayout.size(for: .compact, in: NotchGeometry(notchSize: CGSize(width: 185, height: 32), hasNotch: true, isFloating: false), slotWidth: controller.slotWidth).width / 2
        #expect(outside > edge)
        #expect(place.x < edge, "the bubble stopped at \(place.x), outside the island that ends at \(edge)")
    }

    private final class Place { var x: CGFloat = 0 }
}
