import AppKit
@testable import FeatureTransfers
import NesosKit
import SwiftUI
import Testing

@MainActor
struct TransferViewTests {
    @Test func thePercentageOfTheClosedIslandMoves() async throws {
        let island = IslandController(), feature = TransfersFeature(), id = UUID()
        let context = IslandContext(featureID: "transfers", sink: island)
        feature.receive(.started(id: id, name: "a.zip", url: nil, kind: .downloading, fraction: 0, bytes: nil), in: context)
        let host = NSHostingView(rootView: try #require(island.current?.activity.trailing))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 90, height: 32), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let width = host.fittingSize.width
        feature.receive(.progressed(id: id, fraction: 0.88), in: context)
        try await Task.sleep(for: .milliseconds(100))
        #expect(host.fittingSize.width > width)
        feature.end()
    }
}
