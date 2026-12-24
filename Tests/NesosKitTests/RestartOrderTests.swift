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
        let defaults = try #require(UserDefaults(suiteName: "nesos-tests-\(UUID().uuidString)"))
        let feature = Slow()
        let host = FeatureHost(sink: IslandController(), features: [feature], defaults: defaults)
        host.startEnabled()
        try await Task.sleep(for: .milliseconds(20))
        host.setEnabled("slow", false)
        host.setEnabled("slow", true)
        try await Task.sleep(for: .milliseconds(200))
        #expect(feature.events == ["start", "end", "start"])
        host.setEnabled("slow", false)
        host.setEnabled("slow", true)
        host.setEnabled("slow", false)
        try await Task.sleep(for: .milliseconds(200))
        #expect(feature.events == ["start", "end", "start", "end"], "turned off before it could start again")
        #expect(host.running.isEmpty)
    }
}
