import AppKit
import NesosKit
import Observation
import QuickLookThumbnailing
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
        for await event in TransferMonitor.events(in: downloads) { receive(event, in: context) }
        end()
    }

    func end() {
        model.transfers = []
        model.isPresented = false
    }

    func receive(_ event: TransferEvent, in context: IslandContext) {
        switch event {
        case let .started(id, name, url, kind, fraction, bytes):
            model.transfers.append(Transfer(id: id, name: name, url: url, kind: kind, fraction: fraction, bytes: bytes, firstFraction: fraction))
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

struct Transfer: Identifiable {
    let id: UUID
    let name: String
    let url: URL?
    let kind: TransferKind
    var fraction: Double
    var bytes: Int64?
    var started = Date.now
    /// Where it was when it was first seen, which is not always zero.
    var firstFraction = 0.0

    /// From its average so far. Nil until that means something.
    func pace(at now: Date = .now) -> (bytesPerSecond: Double?, secondsLeft: Double)? {
        let elapsed = now.timeIntervalSince(started), done = fraction - firstFraction
        guard elapsed >= 2, done > 0.001, fraction < 1 else { return nil }
        let speed = done / elapsed
        return (bytes.map { Double($0) * speed }, (1 - fraction) / speed)
    }

    var tint: Color { kind == .receiving ? .cyan : .blue }
    var systemImage: String { kind == .receiving ? AirDrop.systemImage : "arrow.down" }
}

@Observable
final class TransfersModel {
    var transfers: [Transfer] = []
    @ObservationIgnored var isPresented = false

    var pageHeight: CGFloat? {
        transfers.count < 2 ? CardHeight.rowWithGauge
            : CardHeight.list(min(transfers.count, 3), rowHeight: TransferList.rowHeight, spacing: 10, padding: 6) + (transfers.count > 3 ? 20 : 0)
    }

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
            TransferPercent(model: model)
        } expanded: {
            TransferList(model: model)
        }
        .fitted(to: model.pageHeight)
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
            Text("Done")
        } expanded: {
            ActivityCard(Text(verbatim: transfer.name)) {
                FilePreview(transfer: transfer)
            } detail: {
                Text(transfer.kind == .receiving ? "Received with AirDrop" : "Downloaded")
            } actions: {
                if let url = transfer.url {
                    CardButton("Open") { NSWorkspace.shared.open(url) }
                    RoundButton(systemImage: "folder.fill", help: "Show in Finder", size: 32) {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                }
            }
        }
        .fitted(to: CardHeight.row)
        .peek { Text(verbatim: transfer.name).truncationMode(.middle) }
        .announcing()
        .arriving(with: .wave)
        .mood(.cheering)
    }
}

private struct TransferLine: View {
    let model: TransfersModel

    var body: some View {
        Text(verbatim: model.transfers.first?.name ?? "").truncationMode(.middle)
    }
}

/// Reads the model by itself: an activity draws its closed island once, when it is presented.
private struct TransferPercent: View {
    let model: TransfersModel

    var body: some View { Text(model.overall, format: .percent.precision(.fractionLength(0))) }
}

private struct TransferGlyph: View {
    let model: TransfersModel

    var body: some View {
        RingIcon(systemImage: model.transfers.first?.systemImage ?? "arrow.down", progress: .level(model.overall), tint: model.tint)
    }
}

/// What the file looks like. It can be dragged to another app.
private struct FilePreview: View {
    let transfer: Transfer
    @State private var thumbnail: NSImage?

    var body: some View {
        if let url = transfer.url {
            Group {
                if let thumbnail {
                    Image(nsImage: thumbnail).resizable().scaledToFit().clipShape(.rect(cornerRadius: Corner.thumbnail, style: .continuous))
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
                }
            }
            .frame(width: 54, height: 54)
            .draggable(url)
            .help("Drag it to another app")
            .task {
                let request = QLThumbnailGenerator.Request(
                    fileAt: url, size: CGSize(width: 54, height: 54), scale: 2, representationTypes: .thumbnail
                )
                let image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
                thumbnail = image.map { NSImage(cgImage: $0, size: .zero) }
            }
        } else {
            CardIcon(systemImage: transfer.systemImage, tint: transfer.tint)
        }
    }
}

private struct TransferDetail: View {
    let transfer: Transfer

    var body: some View {
        if let pace = transfer.pace() {
            let left = Duration.seconds(pace.secondsLeft.rounded(.up))
                .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 1))
            if let speed = pace.bytesPerSecond {
                Text("\(Int64(speed).formatted(.byteCount(style: .file)))/s · \(left) left")
            } else {
                Text("\(left) left")
            }
        } else {
            Text(transfer.kind == .receiving ? "Receiving with AirDrop" : transfer.kind == .copying ? "Copying…" : "Downloading…")
        }
    }
}

private struct TransferList: View {
    static let rowHeight: CGFloat = 34

    let model: TransfersModel

    var body: some View {
        if model.transfers.count == 1, let transfer = model.transfers.first {
            ActivityCard(Text(verbatim: transfer.name)) {
                CardIcon(systemImage: transfer.systemImage, tint: transfer.tint)
            } detail: {
                TransferDetail(transfer: transfer).monospacedDigit()
            } actions: {
                CardFigure(Text(transfer.fraction, format: .percent.precision(.fractionLength(0))), tint: transfer.tint)
            } footer: {
                LevelGauge(value: transfer.fraction, tint: transfer.tint)
            }
        } else {
            VStack(spacing: 10) {
                ForEach(model.transfers.prefix(3)) { row($0).frame(height: Self.rowHeight) }
                if model.transfers.count > 3 {
                    Text("+\(model.transfers.count - 3) more").font(.system(size: 11)).foregroundStyle(.secondary).frame(height: 10)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func row(_ transfer: Transfer) -> some View {
        HStack(spacing: 12) {
            Image(systemName: transfer.systemImage).foregroundStyle(transfer.tint).frame(width: 20)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(verbatim: transfer.name).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 8)
                    TransferDetail(transfer: transfer).font(.system(size: 11)).foregroundStyle(.ink(.soft)).fixedSize()
                }
                LevelGauge(value: transfer.fraction, tint: transfer.tint)
            }
            Text(transfer.fraction, format: .percent.precision(.fractionLength(0)))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
        }
        .monospacedDigit()
    }
}
