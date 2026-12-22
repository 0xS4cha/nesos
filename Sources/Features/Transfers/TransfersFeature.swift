import AppKit
import NesosKit
import Observation
import SwiftUI

public final class TransfersFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "transfers",
        name: "Downloads & AirDrop",
        systemImage: "arrow.down.circle",
        summary: "Progress of downloads and AirDrop files arriving in your Downloads folder.",
        category: .files,
        tint: .blue,
        enabledByDefault: true
    )

    private let model = TransfersModel()

    public init() {}

    public func run(in context: IslandContext) async {
        guard let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else { return }
        for await event in TransferMonitor.events(in: downloads) {
            switch event {
            case let .started(id, name, url, kind, fraction):
                model.transfers.append(Transfer(id: id, name: name, url: url, kind: kind, fraction: fraction))
            case let .progressed(id, fraction):
                if let index = model.transfers.firstIndex(where: { $0.id == id }) {
                    model.transfers[index].fraction = fraction
                }
            case let .ended(id, completed):
                let transfer = model.transfers.first { $0.id == id }
                model.transfers.removeAll { $0.id == id }
                if completed, let transfer { context.present(.finished(transfer)) }
            }
            if model.transfers.isEmpty {
                context.dismiss("active")
            } else if !model.isPresented {
                context.present(.active(model))
            }
            model.isPresented = !model.transfers.isEmpty
        }
    }
}

struct Transfer: Identifiable {
    let id: UUID
    let name: String
    let url: URL?
    let kind: TransferKind
    var fraction: Double

    var tint: Color { kind == .receiving ? .cyan : .blue }
    var systemImage: String { kind == .receiving ? AirDrop.systemImage : "arrow.down" }
}

@Observable
final class TransfersModel {
    var transfers: [Transfer] = []
    @ObservationIgnored var isPresented = false

    var overall: Double {
        guard !transfers.isEmpty else { return 0 }
        return transfers.map(\.fraction).reduce(0, +) / Double(transfers.count)
    }
    var tint: Color { transfers.contains { $0.kind == .receiving } ? .cyan : .blue }
}

private extension IslandActivity {
    static func active(_ model: TransfersModel) -> Self {
        IslandActivity(key: "active", priority: .normal, accent: .blue) {
            TransferGlyph(model: model)
        } trailing: {
            OverallRing(model: model)
        } expanded: {
            TransferList(model: model)
        }
        .peek { TransferLine(model: model) }
    }

    static func finished(_ transfer: Transfer) -> Self {
        IslandActivity(
            key: "finished",
            priority: .critical,
            lifetime: .transient(.seconds(3)),
            accent: transfer.tint,
            compactWidth: 110
        ) {
            DrawnCheck(tint: transfer.tint).frame(width: 17, height: 17)
        } trailing: {
            Text(transfer.name)
                .truncationMode(.middle)
                .foregroundStyle(.white.opacity(0.85))
        } expanded: {
            HStack(spacing: 14) {
                if let url = transfer.url {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                        .resizable().frame(width: 52, height: 52)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(transfer.name).font(.headline).lineLimit(1)
                    Text(transfer.kind == .receiving ? "Received with AirDrop" : "Downloaded")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let url = transfer.url {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        .buttonStyle(.bordered)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .arriving(with: .wave)
        .mood(.cheering)
    }
}

private struct TransferLine: View {
    let model: TransfersModel

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: model.transfers.first?.name ?? "").truncationMode(.middle)
            Text(model.overall, format: .percent.precision(.fractionLength(0))).monospacedDigit()
        }
    }
}

private struct TransferGlyph: View {
    let model: TransfersModel

    var body: some View {
        Image(systemName: model.transfers.first?.systemImage ?? "arrow.down")
            .foregroundStyle(model.tint)
            .symbolEffect(.pulse, options: .repeating)
    }
}

private struct OverallRing: View {
    let model: TransfersModel

    var body: some View {
        LevelRing(value: model.overall, tint: model.tint, lineWidth: 2.5)
            .frame(width: 18, height: 18)
    }
}

private struct TransferList: View {
    let model: TransfersModel

    var body: some View {
        VStack(spacing: 12) {
            ForEach(model.transfers.prefix(3)) { transfer in
                HStack(spacing: 12) {
                    Image(systemName: transfer.systemImage)
                        .foregroundStyle(transfer.tint)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(transfer.name)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        LevelGauge(value: transfer.fraction, tint: transfer.tint)
                    }
                    Text(transfer.fraction, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
            if model.transfers.count > 3 {
                Text("+\(model.transfers.count - 3) more").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxHeight: .infinity)
    }
}
