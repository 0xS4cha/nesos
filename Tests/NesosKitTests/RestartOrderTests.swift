import Foundation
@testable import NesosKit
import Testing

@MainActor
struct RestartOrderTests {
    /// Takes a moment to put its things away.
    final class Slow: IslandFeature {
        let descriptor = FeatureDescriptor(id: "slow", name: "Slow", systemImage: "circle", enabledByDefault: true)
        var events: [String] = []

        func run(in context: IslandContext) async {
            events.append("start")
            await untilCancelled()
            await Task.detached { try? await Task.sleep(for: .milliseconds(60)) }.value
            events.append("end")
        }
    }

    @Test func aFeatureEndsBeforeItStartsAgain() async throws {
        let defaults = MemoryDefaults()
        let feature = Slow()
        let host = FeatureHost(sink: IslandController(), features: [feature], defaults: defaults)
        host.startEnabled()
        func wait(for count: Int) async throws {
            for _ in 0..<200 where feature.events.count < count { try await Task.sleep(for: .milliseconds(10)) }
        }
        try await wait(for: 1)
        host.setEnabled("slow", false)
        host.setEnabled("slow", true)
        try await wait(for: 3)
        #expect(feature.events == ["start", "end", "start"])
        host.setEnabled("slow", false)
        host.setEnabled("slow", true)
        host.setEnabled("slow", false)
        try await wait(for: 4)
        // Long enough for a start that should not come.
        try await Task.sleep(for: .milliseconds(100))
        #expect(feature.events == ["start", "end", "start", "end"], "turned off before it could start again")
        #expect(host.running.isEmpty)
    }
}
