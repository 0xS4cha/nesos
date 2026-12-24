import CoreGraphics
import SwiftUI

/// Heights of the open island under its header, with the page dots.
public enum CardHeight {
    /// One `ActivityCard`.
    public static let row: CGFloat = 94
    /// One `ActivityCard` with a gauge under it.
    public static let rowWithGauge: CGFloat = 116

    /// A list. Never less than a card, so that the island does not change size for one row.
    public static func list(_ count: Int, rowHeight: CGFloat, spacing: CGFloat, padding: CGFloat = 0) -> CGFloat {
        max(footer + padding * 2 + CGFloat(count) * rowHeight + CGFloat(max(count - 1, 0)) * spacing, row)
    }

    private static let footer: CGFloat = 20
}

/// The usual page of something that happens: what it is, its details, and what can be done about it.
public struct ActivityCard<Icon: View, Detail: View, Actions: View, Footer: View>: View {
    let title: Text
    let icon: Icon
    let detail: Detail
    let actions: Actions
    let footer: Footer

    public init(
        _ title: Text,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder detail: () -> Detail,
        @ViewBuilder actions: () -> Actions,
        @ViewBuilder footer: () -> Footer = { EmptyView() }
    ) {
        self.title = title
        self.icon = icon()
        self.detail = detail()
        self.actions = actions()
        self.footer = footer()
    }

    public var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                icon.frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 3) {
                    title
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    detail
                        .font(.system(size: 13))
                        .foregroundStyle(.ink(.soft))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) { actions }
            }
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A symbol on a tinted square, for cards without an app icon.
public struct CardIcon: View {
    let systemImage: String
    let tint: Color

    public init(systemImage: String, tint: Color) {
        self.systemImage = systemImage
        self.tint = tint
    }

    public var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 24, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 54, height: 54)
            .background(tint.opacity(0.16), in: .rect(cornerRadius: Corner.card, style: .continuous))
    }
}

/// The figure a card is about, such as a percentage.
public struct CardFigure: View {
    let text: Text
    let tint: Color

    public init(_ text: Text, tint: Color = .white) {
        self.text = text
        self.tint = tint
    }

    public var body: some View {
        text
            .font(.system(size: 30, weight: .light))
            .monospacedDigit()
            .foregroundStyle(tint)
            .fixedSize()
    }
}

public struct CardButton: View {
    let title: LocalizedStringKey
    let systemImage: String?
    let tint: Color?
    let action: () -> Void

    @State private var isHovering = false

    public init(_ title: LocalizedStringKey, systemImage: String? = nil, tint: Color? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(tint.map { AnyShapeStyle($0.opacity(isHovering ? 1 : 0.85)) } ?? AnyShapeStyle(.surface(isHovering ? .raised : .control)), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .onHover { isHovering = $0 }
        .animation(.snappy(duration: 0.15), value: isHovering)
        .fixedSize()
    }
}

/// A page with nothing in it yet: one line that says what comes here, and what to do about it.
public struct EmptyPage<Actions: View>: View {
    let systemImage: String
    let text: LocalizedStringKey
    let actions: Actions

    public init(systemImage: String, text: LocalizedStringKey, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.systemImage = systemImage
        self.text = text
        self.actions = actions()
    }

    public var body: some View {
        HStack(spacing: 14) {
            CardIcon(systemImage: systemImage, tint: .white.opacity(0.6))
            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.ink(.soft))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) { actions }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A gauge to drag, or to click where it should go.
public struct LevelSlider: View {
    let value: Double
    let tint: Color
    let change: (Double) -> Void

    @State private var dragged: Double?
    @State private var isHovering = false

    public init(value: Double, tint: Color = .white, change: @escaping (Double) -> Void) {
        self.value = value
        self.tint = tint
        self.change = change
    }

    public var body: some View {
        GeometryReader { proxy in
            LevelGauge(value: dragged ?? value, tint: tint, height: isHovering || dragged != nil ? 10 : 6)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            let level = Self.level(at: gesture.location.x, in: proxy.size.width)
                            guard level != dragged else { return }
                            dragged = level
                            change(level)
                        }
                        .onEnded { _ in dragged = nil }
                )
        }
        .frame(height: 24)
        .onHover { isHovering = $0 }
        .animation(.snappy(duration: 0.15), value: isHovering)
        .accessibilityRepresentation { Slider(value: Binding { value } set: { change($0) }, in: 0...1) }
    }

    static func level(at x: CGFloat, in width: CGFloat) -> Double {
        width > 0 ? min(max(Double(x / width), 0), 1) : 0
    }
}
