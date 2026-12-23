import AppKit
import NesosAPI
import NesosKit
import SwiftUI

struct AgentGlyph: View {
    let agent: CodingAgent
    var isActive = false
    var tint: Color?

    var body: some View {
        switch agent {
        case .claude: ClaudeBurst(isActive: isActive, tint: tint ?? agent.tint)
        case .codex: CodexPrompt(isActive: isActive, tint: tint ?? agent.tint)
        }
    }
}

/// The prompt of a terminal, whose cursor blinks while Codex works.
private struct CodexPrompt: View {
    let isActive: Bool
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Key: Hashable {
        let moves: Bool
        let tint: Color
    }

    var body: some View {
        let moves = isActive && !reduceMotion
        LayerMotion(key: Key(moves: moves, tint: tint)) { size in
            let side = min(size.width, size.height)
            func layer(_ points: [(x: Double, y: Double)]) -> CAShapeLayer {
                let path = CGMutablePath()
                path.addLines(between: points.map { CGPoint(x: size.width / 2 + ($0.x - 0.5) * side, y: size.height / 2 + ($0.y - 0.5) * side) })
                let layer = CAShapeLayer()
                layer.frame = CGRect(origin: .zero, size: size)
                layer.path = path
                layer.fillColor = nil
                layer.strokeColor = NSColor(tint).cgColor
                layer.lineWidth = side * 0.15
                layer.lineCap = .round
                layer.lineJoin = .round
                return layer
            }
            let cursor = layer([(0.56, 0.78), (0.9, 0.78)])
            if moves {
                cursor.add(.loop("opacity", period: 1.2, frames: 24) { 0.15 + 0.85 * min(1, max(0, 0.5 + 2.5 * cos($0 / 1.2 * 2 * .pi))) }, forKey: "blink")
            }
            return [layer([(0.12, 0.22), (0.44, 0.5), (0.12, 0.78)]), cursor]
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// A hand-drawn burst: uneven rays that breathe while Claude works.
private struct ClaudeBurst: View {
    let isActive: Bool
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let lengths: [Double] = [1, 0.82, 0.95, 0.78, 1, 0.86, 0.92, 0.8, 0.98, 0.84, 0.9]
    private static let breath = 2 * Double.pi / 3.4

    private struct Key: Hashable {
        let moves: Bool
        let tint: Color
    }

    var body: some View {
        let moves = isActive && !reduceMotion
        LayerMotion(key: Key(moves: moves, tint: tint)) { size in
            let rays = CAShapeLayer()
            rays.frame = CGRect(origin: .zero, size: size)
            rays.fillColor = NSColor(tint).cgColor
            rays.path = Self.path(in: size, at: nil)
            if moves {
                rays.add(.loop("path", period: Self.breath, frames: 16) { Self.path(in: size, at: $0) }, forKey: "breath")
                rays.add(.turn(period: 12), forKey: "turn")
            }
            return [rays]
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private static func path(in size: CGSize, at time: Double?) -> CGPath {
        let radius = min(size.width, size.height) / 2
        let path = CGMutablePath()
        for (index, length) in lengths.enumerated() {
            let breath = time.map { 0.86 + 0.14 * sin($0 * 3.4 + Double(index) * 1.9) } ?? 1
            let reach = radius * length * breath
            let place = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
                .rotated(by: Double(index) / Double(lengths.count) * 2 * .pi)
            path.move(to: CGPoint(x: 0, y: -radius * 0.05), transform: place)
            path.addLine(to: CGPoint(x: reach * 0.94, y: -radius * 0.095), transform: place)
            path.addQuadCurve(
                to: CGPoint(x: reach * 0.94, y: radius * 0.095), control: CGPoint(x: reach * 1.06, y: 0), transform: place
            )
            path.addLine(to: CGPoint(x: 0, y: radius * 0.05), transform: place)
            path.closeSubpath()
        }
        return path
    }
}

/// Small stars that twinkle in turn.
struct TwinklingStars: View {
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let stars: [(x: Double, y: Double, size: Double, phase: Double)] = [
        (0.16, 0.62, 0.30, 0), (0.47, 0.34, 0.42, 0.36), (0.80, 0.64, 0.34, 0.68),
    ]
    private static let period = 1.5

    private struct Key: Hashable {
        let moves: Bool
        let tint: Color
    }

    var body: some View {
        let moves = !reduceMotion
        LayerMotion(key: Key(moves: moves, tint: tint)) { size in
            Self.stars.map { star in
                let layer = CAShapeLayer()
                layer.position = CGPoint(x: size.width * star.x, y: size.height * star.y)
                layer.fillColor = NSColor(tint).cgColor
                layer.path = Self.star(radius: size.height * star.size)
                if moves {
                    let period = Self.period
                    let glow = { (time: Double) in pow(sin((time / period + star.phase) * .pi), 2) }
                    layer.add(.loop("transform.scale", period: Self.period, frames: 16) { 0.35 + 0.65 * glow($0) }, forKey: "size")
                    layer.add(.loop("opacity", period: Self.period, frames: 16) { 0.25 + 0.75 * glow($0) }, forKey: "glow")
                }
                return layer
            }
        }
    }

    private static func star(radius: Double) -> CGPath {
        let path = CGMutablePath()
        for index in 0...4 {
            let angle = Double(index) * .pi / 2
            let tip = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            if index == 0 { path.move(to: tip) } else { path.addQuadCurve(to: tip, control: .zero) }
        }
        return path
    }
}
