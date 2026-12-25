@testable import FeatureTimer
import Foundation
import NesosKit
import Testing

@MainActor
struct TimerTests {
    private let island = IslandController()
    private let feature = TimerFeature()

    /// Runs the feature for the time of a test.
    private func running(_ test: () -> Void) async throws {
        let minutes = TimerFeature.lastMinutes.value
        defer { TimerFeature.lastMinutes.value = minutes }
        let task = Task { await feature.run(in: IslandContext(featureID: "timer", sink: island)) }
        for _ in 0..<200 where feature.state.timers.isEmpty {
            feature.perform(.start(minutes: 90, name: "probe"))
            if feature.state.timers.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        }
        feature.state.timers.forEach { feature.perform(.cancel($0.id)) }
        test()
        task.cancel()
        await task.value
        #expect(feature.state.timers.isEmpty && island.current == nil)
    }

    private func isShown(_ timer: RunningTimer?, in entry: IslandController.Entry?) -> Bool {
        guard let timer, let entry else { return false }
        return entry.activity.key.hasSuffix(timer.id.uuidString)
    }

    @Test func theFirstToEndComesFirst() async throws {
        try await running {
            feature.perform(.start(minutes: 40, name: "  Laundry "))
            feature.perform(.start(minutes: 9, name: "Pasta"))
            feature.perform(.start(minutes: 20))
            #expect(feature.state.timers.map(\.name) == ["Pasta", "", "Laundry"])
            #expect(isShown(feature.state.timers[0], in: island.current))
            #expect(isShown(feature.state.timers[1], in: island.secondary))

            // More time for the pasta: the unnamed one passes in front.
            let pasta = feature.state.timers[0]
            feature.perform(.adjust(pasta.id, seconds: 15 * 60))
            #expect(feature.state.timers.map(\.name) == ["", "Pasta", "Laundry"])
            #expect(isShown(feature.state.timers[0], in: island.current))

            feature.perform(.cancel(pasta.id))
            #expect(feature.state.timers.map(\.name) == ["", "Laundry"])
            #expect(island.entries.count == 2)
        }
    }

    @Test func thereIsALimit() async throws {
        try await running {
            for minutes in 1...15 { feature.perform(.start(minutes: minutes)) }
            #expect(feature.state.timers.count == TimerFeature.maximum && !feature.state.canAdd)
        }
    }

    @Test func thePageFollowsTheTimers() {
        let state = TimerState()
        #expect(state.pageHeight == nil)
        let one = RunningTimer(name: "", start: .now, end: .now + 60), two = RunningTimer(name: "", start: .now, end: .now + 30)
        state.put(one)
        #expect(state.pageHeight == CardHeight.rowWithGauge)
        state.put(two)
        #expect((state.pageHeight ?? 0) > CardHeight.rowWithGauge)
        state.isAdding = true
        #expect(state.pageHeight == nil)
        state.remove(one.id)
        state.remove(two.id)
        #expect(!state.isAdding)
    }
}
