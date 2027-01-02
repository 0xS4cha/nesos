import NesosKit
import NesosSystem
import SwiftUI

public final class BrightnessFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "brightness",
        name: "Brightness",
        systemImage: "sun.max.fill",
        summary: "Shows the built-in display brightness when it changes.",
        category: .system,
        tint: .yellow,
        enabledByDefault: true
    )

    private var lastAdjustment: ContinuousClock.Instant?

    public init() {}

    public func run(in context: IslandContext) async {
        while !Task.isCancelled {
            await follow(in: context)
            // No built-in display for now: the lid is closed, and can open later.
            try? await Task.sleep(for: .seconds(10))
        }
    }

    private func follow(in context: IslandContext) async {
        var changes = BrightnessChanges(start: DisplayBrightness.builtInDisplay().flatMap(DisplayBrightness.brightness(of:)))
        for await value in DisplayBrightness.updates() {
            let now = ContinuousClock.now
            let isFromIsland = lastAdjustment.map { now - $0 < .seconds(1) } ?? false
            guard changes.isDeliberate(value, at: now) || isFromIsland else { continue }
            context.present(.level(value: value, systemImage: value < 0.5 ? "sun.min.fill" : "sun.max.fill") { [weak self] in
                self?.lastAdjustment = .now
                DisplayBrightness.set($0)
            })
        }
    }
}
