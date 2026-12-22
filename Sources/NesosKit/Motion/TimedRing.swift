import AppKit
import SwiftUI

/// The outline of a glyph in the closed island, filled as something goes on.
public struct ProgressOutline: View {
    public enum Progress: Hashable {
        case level(Double)
        /// Moves by itself from a level to another. Core Animation plays it: the app does nothing meanwhile.
        case moving(from: Double, to: Double, start: Date, end: Date)

        /// Empties until `end`.
        public static func countdown(from start: Date, to end: Date) -> Self { .moving(from: 1, to: 0, start: start, end: end) }

        func level(at date: Date) -> Double {
            switch self {
            case .level(let level): return min(max(level, 0), 1)
            case .moving(let from, let to, let start, let end):
                let length = end.timeIntervalSince(start)
                let part = length > 0 ? min(max(date.timeIntervalSince(start) / length, 0), 1) : 1
                return from + (to - from) * part
            }
        }
    }

    let progress: Progress
    let tint: Color
    let lineWidth: CGFloat
    let cornerRadius: CGFloat?

    /// A circle, or a rounded square with a `cornerRadius`.
    public init(_ progress: Progress, tint: Color, lineWidth: CGFloat = 2, cornerRadius: CGFloat? = nil) {
        self.progress = progress
        self.tint = tint
        self.lineWidth = lineWidth
        self.cornerRadius = cornerRadius
    }

    private struct Key: Hashable {
        let progress: Progress
        let tint: Color
    }

    public var body: some View {
        if case .level(let level) = progress {
            ZStack {
                OutlineShape(cornerRadius: cornerRadius).stroke(tint.opacity(0.28), lineWidth: lineWidth)
                OutlineShape(cornerRadius: cornerRadius).trim(from: 0, to: min(max(level, 0), 1))
                    .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .animation(.smooth, value: level)
            }
            .padding(lineWidth / 2)
        } else {
            LayerMotion(key: Key(progress: progress, tint: tint)) { size in
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
                let path = OutlineShape(cornerRadius: cornerRadius).path(in: rect).cgPath
                return [line(path, alpha: 0.28), moving(line(path, alpha: 1))]
            }
        }
    }

    private func line(_ path: CGPath, alpha: CGFloat) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.path = path
        layer.fillColor = nil
        layer.strokeColor = NSColor(tint).withAlphaComponent(alpha).cgColor
        layer.lineWidth = lineWidth
        layer.lineCap = .round
        return layer
    }

    private func moving(_ layer: CAShapeLayer) -> CAShapeLayer {
        guard case .moving(_, let last, _, let end) = progress else { return layer }
        let now = Date.now
        let left = end.timeIntervalSince(now)
        layer.strokeEnd = last
        if left > 0 {
            let animation = CABasicAnimation(keyPath: "strokeEnd")
            animation.fromValue = progress.level(at: now)
            animation.toValue = last
            animation.duration = left
            // It moves less than a point a second.
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: 1, maximum: 10, preferred: 4)
            layer.add(animation, forKey: "progress")
        }
        return layer
    }
}

/// Starts at the top and goes clockwise.
nonisolated private struct OutlineShape: Shape {
    var cornerRadius: CGFloat?

    func path(in rect: CGRect) -> Path {
        let radius = min(cornerRadius ?? .infinity, rect.width / 2, rect.height / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        let corners = [
            (CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)),
            (CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)),
            (CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.minY)),
            (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.midX, y: rect.minY)),
        ]
        for (corner, next) in corners { path.addArc(tangent1End: corner, tangent2End: next, radius: radius) }
        path.closeSubpath()
        return path
    }
}

/// An icon in its ring: how every activity that goes on looks in the closed island.
public struct RingIcon: View {
    public static let size: CGFloat = 22

    let systemImage: String
    let progress: ProgressOutline.Progress
    let tint: Color
    let size: CGFloat

    public init(systemImage: String, progress: ProgressOutline.Progress, tint: Color, size: CGFloat = Self.size) {
        self.size = size
        self.systemImage = systemImage
        self.progress = progress
        self.tint = tint
    }

    public var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.43, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background { ProgressOutline(progress, tint: tint, lineWidth: size > 30 ? 4 : 2) }
    }
}
