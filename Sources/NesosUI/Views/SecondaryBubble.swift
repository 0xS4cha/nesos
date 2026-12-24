import NesosKit
import SwiftUI

struct SecondaryBubble: View {
    let activity: IslandActivity
    let isHovering: Bool
    let open: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: open) {
                glyph
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .frame(width: IslandLayout.bubbleSize, height: IslandLayout.bubbleSize)
                    .scaleEffect(isHovering ? 1.08 : 1)
                    .contentShape(.rect)
            }
            .help("Open")
            if isHovering, let stop = activity.stop {
                Button {
                    Feedback.play(.tick)
                    stop()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .heavy))
                        .frame(width: 20, height: 20)
                        .background(.surface(.raised), in: .circle)
                        .frame(width: IslandLayout.bubbleStopWidth, height: IslandLayout.bubbleSize)
                        .contentShape(.rect)
                }
                .help("Stop")
                .transition(.scale(0.4).combined(with: .opacity))
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .background(.black, in: .capsule)
        .clipShape(.capsule)
        .animation(IslandAnimation.content, value: isHovering)
    }
}

private extension SecondaryBubble {
    @ViewBuilder var glyph: some View {
        if let bubble = activity.bubble { bubble } else { ShrunkToBubble { activity.leading } }
    }
}

/// What an activity shows beside the notch can be wider than the bubble, which would cut its sides.
struct ShrunkToBubble<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var width: CGFloat = 0

    var body: some View {
        HStack(spacing: 0) { content }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .scaleEffect(Self.scale(for: width))
    }

    static func scale(for width: CGFloat) -> CGFloat {
        width > IslandLayout.bubbleSize - 4 ? (IslandLayout.bubbleSize - 8) / width : 1
    }
}

extension AnyTransition {
    /// Comes off the side of the island like a drop, and flows back into it.
    /// `inset` is how far inside its frame the island's side stands.
    static func drop(from inset: CGFloat) -> AnyTransition {
        .modifier(active: DropAway(progress: 0, inset: inset), identity: DropAway(progress: 1, inset: inset))
    }
}

private struct DropAway: ViewModifier, Animatable {
    var progress: Double
    let inset: CGFloat

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let start = -(IslandLayout.bubbleGap + inset + IslandLayout.bubbleSize + 2)
        let x = start * (1 - progress)
        content
            .opacity(min(max((progress - 0.35) / 0.4, 0), 1))
            .background(alignment: .leading) {
                Capsule().fill(.black).opacity(progress < 1 ? 1 : 0)
            }
            .offset(x: x)
            .background(alignment: .leading) {
                LiquidNeck(progress: progress, edge: -(IslandLayout.bubbleGap + inset + 4), centre: x + IslandLayout.bubbleSize / 2)
                    .fill(.black)
                    .frame(width: IslandLayout.bubbleSize, height: IslandLayout.bubbleSize)
            }
    }
}

/// The liquid between the island's side, at `edge`, and the drop. It thins, breaks, and both ends pull back.
nonisolated struct LiquidNeck: Shape {
    var progress: Double
    var edge: CGFloat
    var centre: CGFloat

    static let breaking = 0.74

    func path(in rect: CGRect) -> Path {
        let radius = rect.height / 2
        let y = rect.midY
        var path = Path()
        guard progress > 0, progress < 1 else { return path }
        if progress < Self.breaking {
            let stretch = progress / Self.breaking
            let atEdge = radius * (1 - 0.3 * stretch)
            // At -0.82 radius the two curves meet in the middle.
            let waist = radius * (1 - 1.82 * stretch)
            let middle = (edge + centre) / 2
            path.move(to: CGPoint(x: edge, y: y - atEdge))
            path.addQuadCurve(to: CGPoint(x: centre, y: y - radius * 0.94), control: CGPoint(x: middle, y: y - waist))
            path.addLine(to: CGPoint(x: centre, y: y + radius * 0.94))
            path.addQuadCurve(to: CGPoint(x: edge, y: y + atEdge), control: CGPoint(x: middle, y: y + waist))
            path.closeSubpath()
        } else {
            let left = 1 - (progress - Self.breaking) / (1 - Self.breaking)
            let reach = (centre - radius - edge) / 2 * left
            path.move(to: CGPoint(x: edge, y: y - radius * 0.7 * left))
            path.addQuadCurve(to: CGPoint(x: edge + reach, y: y), control: CGPoint(x: edge + reach * 0.3, y: y))
            path.addQuadCurve(to: CGPoint(x: edge, y: y + radius * 0.7 * left), control: CGPoint(x: edge + reach * 0.3, y: y))
            path.closeSubpath()
            path.move(to: CGPoint(x: centre, y: y - radius * 0.9 * left))
            path.addQuadCurve(to: CGPoint(x: centre - radius - reach, y: y), control: CGPoint(x: centre - radius, y: y - 1))
            path.addQuadCurve(to: CGPoint(x: centre, y: y + radius * 0.9 * left), control: CGPoint(x: centre - radius, y: y + 1))
            path.closeSubpath()
        }
        return path
    }
}
