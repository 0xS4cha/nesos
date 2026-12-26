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
        model.didFinish = { context.present(.finished($0)) }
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

private extension IslandActivity {
    static func finished(_ outcome: ShelfModel.Outcome) -> Self {
        let isDone = if case .made = outcome { true } else { false }
        let tint: Color = isDone ? .green : .orange
        return IslandActivity(key: "made", priority: .critical, lifetime: .transient(.seconds(3)), accent: tint, compactWidth: 110) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundStyle(tint)
        } trailing: {
            switch outcome {
            case .made(.zip, _): Text("Compressed")
            case .made(.convert(let format), _): Text(verbatim: format.name)
            case .made(.lighten, let saved): Text(verbatim: "−" + (saved ?? 0).formatted(.percent.precision(.fractionLength(0))))
            case .alreadyLight: Text("Already light")
            case .failed: Text("Not possible")
            }
        }
        .arriving(with: isDone ? nil : .shake)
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
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(model.items, id: \.self) { url in
                            FileTile(url: url, model: model)
                        }
                    }
                }
                VStack(spacing: 6) {
                    ShelfButton(systemImage: "doc.zipper", help: "Compress all") {
                        Task { await model.make(.zip, of: model.items) }
                    }
                    .disabled(!model.busy.isEmpty)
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
    let model: ShelfModel
    @State private var isHovering = false

    var body: some View {
        let isBusy = model.busy.contains(url)
        VStack(spacing: 6) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 48, height: 48)
                .opacity(isBusy ? 0.35 : 1)
                .overlay { if isBusy { ProgressView().controlSize(.small) } }
            Text(url.lastPathComponent)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 76)
        }
        .padding(6)
        .overlay(alignment: .topTrailing) {
            if isHovering, !isBusy {
                Menu { work } label: {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(.surface(.raised), in: .circle)
                        .contentShape(.circle)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Compress or convert")
            }
        }
        .contentShape(.rect)
        .onHover { isHovering = $0 }
        .draggable(url)
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("AirDrop") { AirDrop.share([url]) }
            Divider()
            work.disabled(isBusy)
            Divider()
            Button("Remove from Shelf", role: .destructive) { model.remove(url) }
        }
        .help(url.path)
    }

    @ViewBuilder
    private var work: some View {
        if FileWork.isPicture(url) { Button("Make Lighter", systemImage: "arrow.down.right.and.arrow.up.left") { make(.lighten) } }
        ForEach(FileWork.formats(for: url), id: \.self) { format in
            Button("Convert to \(format.name)", systemImage: "photo") { make(.convert(format)) }
        }
        Button("Compress", systemImage: "doc.zipper") { make(.zip) }
    }

    private func make(_ work: ShelfModel.Work) {
        Task { await model.make(work, of: [url]) }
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
