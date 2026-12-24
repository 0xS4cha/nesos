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

    private let model = VolumeModel()

    public init() {}

    public func run(in context: IslandContext) async {
        var previous: VolumeLevel?
        for await level in SystemVolume.updates() {
            if let previous, previous != level {
                let value = level.isMuted ? 0 : level.value, symbol = symbol(for: level)
                context.present(
                    .level(value: value, systemImage: symbol)
                        .expanding { VolumeCard(model: model, value: value, isMuted: level.isMuted, systemImage: symbol) }
                        .fitted(to: self.model.pageHeight)
                )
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

@MainActor
@Observable
final class VolumeModel {
    private(set) var outputs: [AudioOutput] = []
    private(set) var current: UInt32?

    /// The outputs only show when there is a choice.
    var pageHeight: CGFloat { outputs.count > 1 ? 130 : CardHeight.row }

    func refresh() {
        let outputs = SystemVolume.outputs()
        if outputs != self.outputs { self.outputs = outputs }
        if SystemVolume.currentOutput != current { current = SystemVolume.currentOutput }
    }

    func select(_ output: AudioOutput) {
        Feedback.play(.tick)
        SystemVolume.select(output)
        current = output.id
    }
}

private struct VolumeCard: View {
    let model: VolumeModel
    let value: Double
    let isMuted: Bool
    let systemImage: String

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                RoundButton(systemImage: systemImage, help: isMuted ? "Unmute" : "Mute", size: 40, tint: isMuted ? .red : nil) {
                    SystemVolume.setMuted(!isMuted)
                }
                LevelSlider(value: value, change: SystemVolume.set)
                CardFigure(Text(value, format: .percent.precision(.fractionLength(0)))).frame(width: 76, alignment: .trailing)
            }
            if model.outputs.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(model.outputs) { OutputChip(output: $0, isOn: $0.id == model.current, select: model.select) }
                    }
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear(perform: model.refresh)
        // The card is made again each time the level changes, such as on another output.
        .onChange(of: value) { model.refresh() }
    }
}

private struct OutputChip: View {
    let output: AudioOutput
    let isOn: Bool
    let select: (AudioOutput) -> Void

    var body: some View {
        Button { select(output) } label: {
            HStack(spacing: 6) {
                Image(systemName: output.systemImage)
                Text(verbatim: output.name).lineLimit(1)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(isOn ? AnyShapeStyle(.black) : AnyShapeStyle(.ink(.strong)))
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.surface(.control)), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
