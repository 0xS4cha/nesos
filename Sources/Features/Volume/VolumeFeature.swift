import NesosKit
import NesosSystem
import SwiftUI

public final class VolumeFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "volume",
        name: "Volume",
        systemImage: "speaker.wave.2.fill",
        summary: "Shows the volume when it changes.",
        category: .system,
        tint: .indigo,
        enabledByDefault: true
    )

    public init() {}

    public func run(in context: IslandContext) async {
        var previous: VolumeLevel?
        for await level in SystemVolume.updates() {
            if let previous, previous != level {
                context.present(.level(value: level.isMuted ? 0 : level.value, systemImage: symbol(for: level)))
            }
            previous = level
        }
    }

    private func symbol(for level: VolumeLevel) -> String {
        if level.isMuted || level.value == 0 { return "speaker.slash.fill" }
        return switch level.value {
        case ..<0.34: "speaker.wave.1.fill"
        case ..<0.67: "speaker.wave.2.fill"
        default: "speaker.wave.3.fill"
        }
    }
}
