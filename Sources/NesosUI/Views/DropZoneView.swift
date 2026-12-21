import NesosKit
import SwiftUI

struct DropZoneView: View {
    let targets: [DropTarget]
    let finished: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if targets.isEmpty {
                Label("Nothing here accepts files", systemImage: "nosign")
                    .foregroundStyle(.secondary)
            }
            ForEach(targets) { target in
                DropTile(target: target, finished: finished)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct DropTile: View {
    let target: DropTarget
    let finished: () -> Void

    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: target.systemImage)
                .font(.system(size: 26, weight: .semibold))
                .symbolEffect(.bounce, value: isTargeted)
            Text(target.title)
                .font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(isTargeted ? target.tint : .white.opacity(0.75))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(target.tint.opacity(isTargeted ? 0.22 : 0.08))
                .strokeBorder(target.tint.opacity(isTargeted ? 0.9 : 0.3),
                              style: StrokeStyle(lineWidth: 1.5, dash: isTargeted ? [] : [6, 5]))
        }
        .scaleEffect(isTargeted ? 1.03 : 1)
        .animation(.snappy(duration: 0.2), value: isTargeted)
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            target.perform(files)
            finished()
            return true
        } isTargeted: {
            isTargeted = $0
        }
    }
}
