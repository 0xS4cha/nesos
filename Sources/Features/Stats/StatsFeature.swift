import NesosKit
import SwiftUI

public final class StatsFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "stats",
        name: "System Stats",
        systemImage: "gauge.with.dots.needle.50percent",
        summary: "Processor, memory, network and disk at a glance.",
        category: .tools,
        tint: .pink
    )

    private let model = StatsModel()

    public init() {}

    public func makeHomeWidget() -> AnyView? {
        AnyView(StatsPage(model: model))
    }

    public func makeHomeTiles() -> [HomeTile] {
        [
            HomeTile(id: "stats.cpu", title: String(localized: "CPU"), systemImage: "cpu") { [model] _ in
                LoadTile(model: model, title: "CPU", systemImage: "cpu", tint: .pink, load: \.cpu)
            },
            HomeTile(id: "stats.memory", title: String(localized: "Memory"), systemImage: "memorychip") { [model] _ in
                LoadTile(model: model, title: "Memory", systemImage: "memorychip", tint: .purple, load: \.memory)
            },
        ]
    }

    public func run(in context: IslandContext) async {
        var sampler = StatsSampler()
        while !Task.isCancelled {
            model.append(sampler.sample())
            try? await Task.sleep(for: .seconds(2))
        }
    }
}

@MainActor
@Observable
final class StatsModel {
    static let length = 30

    private(set) var samples: [StatsSample] = []

    var latest: StatsSample? { samples.last }

    func append(_ sample: StatsSample) {
        samples.append(sample)
        if samples.count > Self.length { samples.removeFirst(samples.count - Self.length) }
    }
}

private struct LoadTile: View {
    let model: StatsModel
    let title: LocalizedStringKey
    let systemImage: String
    let tint: Color
    let load: (StatsSample) -> Double

    var body: some View {
        TileFace(systemImage: systemImage, tint: tint, title: Text(title)) {
            Text(model.latest.map(load) ?? 0, format: .percent.precision(.fractionLength(0)))
        }
        .background {
            Sparkline(values: model.samples.map(load), tint: tint).opacity(0.5).padding(.top, 26)
        }
    }
}

private struct StatsPage: View {
    let model: StatsModel

    var body: some View {
        let latest = model.latest
        let peak = max(model.samples.map { max($0.download, $0.upload) }.max() ?? 0, 1)
        HStack(spacing: 10) {
            Card(title: "CPU", value: latest.map { percent($0.cpu) } ?? "–", detail: nil, tint: .pink) {
                Sparkline(values: model.samples.map(\.cpu), tint: .pink)
            }
            Card(title: "Memory", value: latest.map { percent($0.memory) } ?? "–",
                 detail: latest.map { "\(bytes(Int64($0.memoryUsed))) / \(bytes(Int64($0.memoryTotal)))" }, tint: .purple) {
                Sparkline(values: model.samples.map(\.memory), tint: .purple)
            }
            Card(title: "Network", value: latest.map { "↓ " + rate($0.download) } ?? "–",
                 detail: latest.map { "↑ " + rate($0.upload) }, tint: .cyan) {
                Sparkline(values: model.samples.map { $0.download / peak }, tint: .cyan)
            }
            Card(title: "Disk", value: latest.map { bytes($0.diskFree) } ?? "–", detail: String(localized: "free"), tint: .orange) {
                LevelGauge(value: latest?.disk ?? 0, tint: .orange)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 6)
    }

    private func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }

    private func bytes(_ value: Int64) -> String {
        value.formatted(.byteCount(style: .memory))
    }

    private func rate(_ value: Double) -> String {
        Int64(value).formatted(.byteCount(style: .binary)) + "/s"
    }
}

private struct Card<Graph: View>: View {
    let title: LocalizedStringKey
    let value: String
    let detail: String?
    let tint: Color
    @ViewBuilder let graph: Graph

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(detail ?? " ")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            graph
                .frame(maxHeight: .infinity)
        }
        .monospacedDigit()
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.surface(.card), in: .rect(cornerRadius: Corner.card, style: .continuous))
    }
}

private struct Sparkline: View {
    let values: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let points = points(in: proxy.size)
            ZStack {
                if points.count > 1 {
                    Path { path in
                        path.move(to: CGPoint(x: points[0].x, y: proxy.size.height))
                        points.forEach { path.addLine(to: $0) }
                        path.addLine(to: CGPoint(x: points[points.count - 1].x, y: proxy.size.height))
                        path.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                    Path { path in path.addLines(points) }
                        .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .animation(.smooth, value: values)
    }

    private func points(in size: CGSize) -> [CGPoint] {
        let step = size.width / CGFloat(StatsModel.length - 1)
        let offset = CGFloat(StatsModel.length - values.count) * step
        return values.enumerated().map { index, value in
            CGPoint(x: offset + CGFloat(index) * step, y: size.height * (1 - CGFloat(min(max(value, 0), 1))) )
        }
    }
}
