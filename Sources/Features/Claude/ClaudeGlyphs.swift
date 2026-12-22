import SwiftUI

enum ClaudePalette {
    static let tint = Color(red: 0.85, green: 0.47, blue: 0.34)
}

/// A hand-drawn burst: uneven rays that breathe while Claude works.
struct ClaudeBurst: View {
    var isActive = false
    var tint = ClaudePalette.tint

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let lengths: [Double] = [1, 0.82, 0.95, 0.78, 1, 0.86, 0.92, 0.8, 0.98, 0.84, 0.9]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isActive || reduceMotion)) { timeline in
            let time = isActive && !reduceMotion ? timeline.date.timeIntervalSinceReferenceDate : 0
            Canvas { context, size in
                let radius = min(size.width, size.height) / 2
                context.translateBy(x: size.width / 2, y: size.height / 2)
                context.rotate(by: .radians(time.truncatingRemainder(dividingBy: 12) / 12 * 2 * .pi))
                for (index, length) in Self.lengths.enumerated() {
                    let angle = Double(index) / Double(Self.lengths.count) * 2 * .pi
                    let breath = isActive ? 0.86 + 0.14 * sin(time * 3.4 + Double(index) * 1.9) : 1
                    let reach = radius * length * breath
                    var ray = Path()
                    ray.move(to: CGPoint(x: 0, y: -radius * 0.05))
                    ray.addLine(to: CGPoint(x: reach * 0.94, y: -radius * 0.095))
                    ray.addQuadCurve(to: CGPoint(x: reach * 0.94, y: radius * 0.095), control: CGPoint(x: reach * 1.06, y: 0))
                    ray.addLine(to: CGPoint(x: 0, y: radius * 0.05))
                    ray.closeSubpath()
                    context.fill(ray.applying(CGAffineTransform(rotationAngle: angle)), with: .color(tint))
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Small stars that twinkle in turn.
struct TwinklingStars: View {
    var tint = ClaudePalette.tint

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let stars: [(x: Double, y: Double, size: Double, phase: Double)] = [
        (0.16, 0.62, 0.30, 0), (0.47, 0.34, 0.42, 0.36), (0.80, 0.64, 0.34, 0.68),
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                for star in Self.stars {
                    let cycle = (time / 1.5 + star.phase).truncatingRemainder(dividingBy: 1)
                    let glow = reduceMotion ? 1 : pow(sin(cycle * .pi), 2)
                    let radius = size.height * star.size * (0.35 + 0.65 * glow)
                    let center = CGPoint(x: size.width * star.x, y: size.height * star.y)
                    context.fill(Self.star(at: center, radius: radius), with: .color(tint.opacity(0.25 + 0.75 * glow)))
                }
            }
        }
    }

    private static func star(at center: CGPoint, radius: Double) -> Path {
        var path = Path()
        for index in 0...4 {
            let angle = Double(index) * .pi / 2
            let tip = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if index == 0 { path.move(to: tip) } else { path.addQuadCurve(to: tip, control: center) }
        }
        return path
    }
}
