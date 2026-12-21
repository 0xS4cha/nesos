import SwiftUI

public struct LevelRing: View {
    let value: Double
    let tint: Color
    let lineWidth: CGFloat
    let label: String?

    public init(value: Double, tint: Color, lineWidth: CGFloat = 3, label: String? = nil) {
        self.value = min(max(value, 0), 1)
        self.tint = tint
        self.lineWidth = lineWidth
        self.label = label
    }

    public var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.25), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: value)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if let label {
                Text(label)
                    .font(.system(size: 9, weight: .bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(tint)
                    .padding(lineWidth)
            }
        }
        .animation(.smooth, value: value)
    }
}

public extension Color {
    static func batteryTint(_ level: Double) -> Color {
        level <= 0.2 ? .red : .green
    }
}
