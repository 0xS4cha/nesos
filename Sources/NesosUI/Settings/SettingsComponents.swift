import NesosKit
import SwiftUI

struct IconTile: View {
    let systemImage: String
    let tint: Color
    var size: CGFloat = 24
    var isDimmed = false

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(tint)
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.28), .black.opacity(0.08)], startPoint: .top, endPoint: .bottom))
            )
            .overlay {
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
            }
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
            )
            .frame(width: size, height: size)
            .saturation(isDimmed ? 0 : 1)
            .opacity(isDimmed ? 0.55 : 1)
    }
}

struct PaneHeader: View {
    let title: String
    let systemImage: String
    let tint: Color
    var subtitle: String?
    var isDimmed = false

    var body: some View {
        HStack(spacing: 12) {
            IconTile(systemImage: systemImage, tint: tint, size: 34, isDimmed: isDimmed)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.title2.weight(.semibold))
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        .padding(.top, 18)
        .padding(.bottom, 2)
        .animation(IslandAnimation.content, value: isDimmed)
    }
}

struct SettingsPage<Content: View>: View {
    let title: String
    let systemImage: String
    let tint: Color
    var subtitle: String?
    var isDimmed = false
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: title, systemImage: systemImage, tint: tint, subtitle: subtitle, isDimmed: isDimmed)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// `Slider(step:)` draws a tick for every step: with hundreds of them, the page takes a second to open.
struct SteppedSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    init(value: Binding<Double>, in range: ClosedRange<Double>, step: Double = 1) {
        _value = value
        self.range = range
        self.step = step
    }

    var body: some View {
        Slider(value: Binding {
            value
        } set: { new in
            let rounded = min(max((new / step).rounded() * step, range.lowerBound), range.upperBound)
            if rounded != value { value = rounded }
        }, in: range)
    }
}

struct TileOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: LocalizedStringKey
    let preview: AnyView

    var id: Value { value }

    init(_ value: Value, _ title: LocalizedStringKey, @ViewBuilder preview: () -> some View) {
        self.value = value
        self.title = title
        self.preview = AnyView(preview())
    }
}

struct TilePicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [TileOption<Value>]
    @Namespace private var ring

    var body: some View {
        HStack(spacing: 12) {
            ForEach(options) { option in
                let isSelected = option.value == selection
                Button {
                    withAnimation(IslandAnimation.open) { selection = option.value }
                } label: {
                    VStack(spacing: 7) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(.quaternary.opacity(isSelected ? 1 : 0.6))
                            option.preview
                                .scaleEffect(isSelected ? 1 : 0.94)
                        }
                        .frame(height: 64)
                        .overlay {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .strokeBorder(Color.accentColor, lineWidth: 2.5)
                                    .padding(-4)
                                    .matchedGeometryEffect(id: "ring", in: ring)
                            }
                        }
                        Text(option.title)
                            .font(.callout.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(TilePressStyle())
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 6)
    }
}

private struct TilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

struct MiniIsland: View {
    var fill: AnyShapeStyle = AnyShapeStyle(.black)
    var stroke: Color = .clear
    var width: CGFloat = 70
    var height: CGFloat = 20
    var attached = true

    var body: some View {
        let shape = IslandShape(topRadius: attached ? 4 : 0, bottomRadius: attached ? 8 : height / 2, isFloating: !attached)
        shape.fill(fill)
            .overlay(shape.strokeBorder(stroke, lineWidth: 1.5))
            .frame(width: width, height: height)
    }
}

struct WallpaperPreview<Content: View>: View {
    var alignment: Alignment = .top
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: alignment) {
            LinearGradient(colors: [.indigo.opacity(0.55), .pink.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing)
            content
        }
        .clipShape(.rect(cornerRadius: 9, style: .continuous))
        .padding(6)
    }
}
