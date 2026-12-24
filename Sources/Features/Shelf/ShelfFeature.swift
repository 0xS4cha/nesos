import AppKit
import NesosKit
import SwiftUI

public final class ShelfFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "shelf",
        name: "Shelf & AirDrop",
        systemImage: "tray.full",
        summary: "Drag files onto the notch to park them, or to send them with AirDrop.",
        category: .files,
        tint: .brown,
        enabledByDefault: true
    )

    private let model = ShelfModel()
    private var context: IslandContext?

    public init() {}

    public func run(in context: IslandContext) async {
        self.context = context
        await untilCancelled()
        self.context = nil
    }

    public func makeHomeWidget() -> AnyView? {
        AnyView(ShelfView(model: model))
    }

    public var pageHeight: CGFloat? { model.items.isEmpty ? CardHeight.row : 140 }

    public func makeDropTargets() -> [DropTarget] {
        [
            DropTarget(id: "shelf", title: "Shelf", systemImage: "tray.and.arrow.down.fill", tint: .blue) { [weak self] urls in
                self?.model.add(urls)
                self?.announce(count: urls.count)
            },
            DropTarget(id: "airdrop", title: "AirDrop", systemImage: AirDrop.systemImage, tint: .cyan) { urls in
                AirDrop.share(urls)
            },
        ]
    }

    private func announce(count: Int) {
        context?.present(IslandActivity(
            key: "added",
            priority: .critical,
            lifetime: .transient(.seconds(2)),
            accent: .blue,
            compactWidth: 70
        ) {
            Image(systemName: "tray.and.arrow.down.fill").foregroundStyle(.blue)
        } trailing: {
            Text("+\(count)")
        })
    }
}

private struct ShelfView: View {
    let model: ShelfModel

    var body: some View {
        if model.items.isEmpty {
            HStack(spacing: 12) {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 22))
                Text("Drag files onto the notch to keep them here")
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: Corner.panel, style: .continuous)
                    .strokeBorder(.surface(.raised), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            }
        } else {
            HStack(spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(model.items, id: \.self) { url in
                            FileTile(url: url) { model.remove(url) }
                        }
                    }
                }
                VStack(spacing: 8) {
                    ShelfButton(systemImage: AirDrop.systemImage, help: "AirDrop all") {
                        AirDrop.share(model.items)
                    }
                    ShelfButton(systemImage: "trash", help: "Clear the shelf") {
                        withAnimation(.snappy) { model.clear() }
                    }
                }
            }
        }
    }
}

private struct FileTile: View {
    let url: URL
    let remove: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 48, height: 48)
            Text(url.lastPathComponent)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 76)
        }
        .padding(6)
        .contentShape(.rect)
        .draggable(url)
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("AirDrop") { AirDrop.share([url]) }
            Divider()
            Button("Remove from Shelf", role: .destructive, action: remove)
        }
        .help(url.path)
    }
}

private struct ShelfButton: View {
    let systemImage: String
    let help: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 34, height: 34)
                .background(.surface(.control), in: .circle)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
