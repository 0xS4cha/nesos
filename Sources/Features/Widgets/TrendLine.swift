import SwiftUI

/// The chart of a widget. It bends from its old values to the new ones.
struct TrendLine: View {
    let points: [Double]
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            TrendShape(points: Trend(points), isFilled: true)
                .fill(LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
            TrendShape(points: Trend(points), isFilled: false)
                .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: points)
        .frame(minHeight: 20)
        .accessibilityHidden(true)
    }
}

nonisolated struct TrendShape: Shape {
    var points: Trend
    let isFilled: Bool

    var animatableData: Trend {
        get { points }
        set { points = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard points.values.count > 1 else { return path }
        let step = rect.width / CGFloat(points.values.count - 1)
        path.addLines(points.values.enumerated().map { CGPoint(x: rect.minX + CGFloat($0) * step, y: rect.minY + rect.height * (1 - $1)) })
        if isFilled {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

/// The heights of a line, that SwiftUI can mix even when their number changes.
nonisolated struct Trend: VectorArithmetic, Sendable {
    var values: [Double]

    init(_ values: [Double]) { self.values = values }

    static var zero: Trend { Trend([]) }

    static func + (left: Trend, right: Trend) -> Trend { mix(left, right, +) }
    static func - (left: Trend, right: Trend) -> Trend { mix(left, right, -) }

    mutating func scale(by amount: Double) { for index in values.indices { values[index] *= amount } }

    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }

    /// The same line, drawn with `count` points.
    func resampled(to count: Int) -> [Double] {
        guard count != values.count, count > 0 else { return values }
        guard let first = values.first else { return Array(repeating: 0, count: count) }
        guard values.count > 1, count > 1 else { return Array(repeating: first, count: count) }
        return (0..<count).map { index in
            let place = Double(index) * Double(values.count - 1) / Double(count - 1)
            let before = min(Int(place), values.count - 2)
            return values[before] + (values[before + 1] - values[before]) * (place - Double(before))
        }
    }

    private static func mix(_ left: Trend, _ right: Trend, _ operation: (Double, Double) -> Double) -> Trend {
        let count = max(left.values.count, right.values.count)
        return Trend(zip(left.resampled(to: count), right.resampled(to: count)).map(operation))
    }
}
