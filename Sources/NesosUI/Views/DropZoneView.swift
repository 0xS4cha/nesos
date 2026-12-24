import NesosKit
import SwiftUI

/// Only draws the tiles: `FileCatcher` takes the files.
struct DropZoneView: View {
    let targets: [DropTarget]

    @Environment(\.fileDropZone) private var zone

    var body: some View {
        HStack(spacing: 12) {
            if targets.isEmpty {
                Label("Nothing here accepts files", systemImage: "nosign")
                    .foregroundStyle(.secondary)
            }
            ForEach(targets) { target in
                DropTile(target: target, isTargeted: zone?.hovered == target.id)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { zone?.frames[target.id] = $0 }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDisappear { zone?.frames = [:] }
    }
}

private struct DropTile: View {
    let target: DropTarget
    let isTargeted: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: target.systemImage)
                .font(.system(size: 26, weight: .semibold))
                .symbolEffect(.bounce, value: isTargeted)
            Text(target.title)
                .font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(isTargeted ? AnyShapeStyle(target.tint) : AnyShapeStyle(.ink(.soft)))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: Corner.panel, style: .continuous)
                .fill(target.tint.opacity(isTargeted ? 0.22 : 0.08))
                .strokeBorder(target.tint.opacity(isTargeted ? 0.9 : 0.3),
                              style: StrokeStyle(lineWidth: 1.5, dash: isTargeted ? [] : [6, 5]))
        }
        .scaleEffect(isTargeted ? 1.03 : 1)
        .animation(.snappy(duration: 0.2), value: isTargeted)
    }
}
