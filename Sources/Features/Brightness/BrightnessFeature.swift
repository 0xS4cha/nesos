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

    static let minimumStep = 0.005

    public init() {}

    public func run(in context: IslandContext) async {
        var previous = DisplayBrightness.builtInDisplay().flatMap(DisplayBrightness.brightness(of:))
        for await value in DisplayBrightness.updates() {
            if let previous, abs(previous - value) < Self.minimumStep { continue }
            context.present(.level(value: value, systemImage: value < 0.5 ? "sun.min.fill" : "sun.max.fill", adjust: DisplayBrightness.set))
            previous = value
        }
    }
}
