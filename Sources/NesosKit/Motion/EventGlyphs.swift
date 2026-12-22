import SwiftUI

/// A check that draws itself when it appears.
public struct DrawnCheck: View {
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ring = 0.0
    @State private var check = 0.0

    public init(tint: Color) { self.tint = tint }

    public var body: some View {
        GeometryReader { proxy in
            let width = max(min(proxy.size.width, proxy.size.height) * 0.12, 1.5)
            let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
            ZStack {
                Circle().fill(tint.opacity(0.2 * check))
                Circle().trim(from: 0, to: ring).stroke(tint, style: style).rotationEffect(.degrees(-90))
                CheckShape().trim(from: 0, to: check).stroke(tint, style: style)
            }
            .padding(width / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { ring = 1 }
            withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.7).delay(0.25)) { check = 1 }
        }
    }
}

nonisolated private struct CheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.minY + rect.height * 0.53))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.68))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.72, y: rect.minY + rect.height * 0.35))
        }
    }
}

/// A bell that swings a few times, rests, and starts again.
public struct RingingBell: View {
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(tint: Color) { self.tint = tint }

    public var body: some View {
        Image(systemName: "bell.fill")
            .foregroundStyle(tint)
            .keyframeAnimator(initialValue: 0.0, repeating: !reduceMotion) { bell, angle in
                bell.rotationEffect(.degrees(angle), anchor: .top)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(18, duration: 0.09)
                    CubicKeyframe(-16, duration: 0.14)
                    CubicKeyframe(13, duration: 0.14)
                    CubicKeyframe(-9, duration: 0.14)
                    CubicKeyframe(5, duration: 0.14)
                    CubicKeyframe(0, duration: 0.14)
                    LinearKeyframe(0, duration: 0.7)
                }
            }
    }
}
