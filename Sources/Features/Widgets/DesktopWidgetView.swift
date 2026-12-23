import NesosKit
import SwiftUI

struct DesktopWidgetView: View {
    let model: WidgetsModel
    let file: String
    let settings: () -> Void
    let drag: (CGSize) -> Void
    let drop: () -> Void

    @AppStorage(IslandSettings.look.key) private var look = IslandSettings.look.defaultValue

    var body: some View {
        if let script = model.scripts.first(where: { $0.id == file }), let place = model.desktop.place(of: file) {
            Group {
                switch place.size {
                case .small: DesktopTile(state: model.states[file] ?? .init(), name: model.library.cards[file]?.card().name ?? script.name)
                case .medium, .large: WidgetPage(model: model, script: script, hasControls: false, isTall: place.size == .large)
                    .padding(.horizontal, 16)
                    // Four rows fit in the medium size.
                    .padding(.vertical, place.size == .large ? 10 : 2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(.white)
            .fontDesign(look == IslandLook.classic.rawValue ? .default : .rounded)
            .desktopBackground(isGlass: look == IslandLook.glass.rawValue)
            .contentShape(.rect(cornerRadius: Self.radius, style: .continuous))
            .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global).onChanged { drag($0.translation) }.onEnded { _ in drop() })
            .contextMenu {
                Picker("Size", selection: Binding { place.size } set: { model.desktop.resize(file, to: $0, area: NSScreen.with(id: place.screen)?.visibleFrame.size) }) {
                    ForEach(DesktopPlace.Size.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                Divider()
                Button("Refresh") { model.run(script) }
                Button("Widget Settings…", action: settings)
                Divider()
                Button("Remove from Desktop") { model.desktop.remove(file) }
            }
            .environment(\.colorScheme, .dark)
        }
    }

    static let radius: CGFloat = 24
}

extension DesktopPlace.Size {
    var title: LocalizedStringKey {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        }
    }
}

/// The small size: one thing to read from afar.
struct DesktopTile: View {
    let state: WidgetsModel.State
    let name: String

    var body: some View {
        let content = state.content
        let tint = content?.color?.tint ?? .white
        let row = content?.value == nil && content?.until == nil ? content?.rows?.first : nil
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: state.failure == nil ? Symbol.valid(content?.icon) ?? "curlybraces" : "exclamationmark.triangle.fill")
                    .foregroundStyle(state.failure == nil ? tint : .orange)
                Text(verbatim: content?.title?.text ?? name).lineLimit(1)
            }
            .font(.system(size: 13, weight: .semibold))
            Spacer(minLength: 0)
            if let failure = state.failure {
                Text(verbatim: failure.message).font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.7)).lineLimit(5)
            } else if let content {
                if !content.points.isEmpty { Line(points: content.points, tint: tint).frame(height: 34) }
                WidgetValue(content.value?.text ?? row?.value?.text ?? content.text?.text, until: content.until?.date ?? row?.until?.date)
                    .font(.system(size: 34, weight: .light))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(tint)
                if let caption = row != nil ? row?.label : content.caption {
                    Text(verbatim: caption.text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
                }
                if let progress = content.progress { LevelGauge(value: progress, tint: tint).padding(.top, 4) }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(16)
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    @ViewBuilder
    func desktopBackground(isGlass: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: DesktopWidgetView.radius, style: .continuous)
        if !isGlass {
            background(.black, in: shape).overlay(shape.strokeBorder(.white.opacity(0.1)))
        } else if #available(macOS 26, *) {
            // Dark enough for white text on a bright wallpaper.
            glassEffect(.regular.tint(.black.opacity(0.4)), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape).overlay(shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
        }
    }
}
