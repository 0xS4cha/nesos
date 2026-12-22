import SwiftUI

public struct LevelGauge: View {
    let value: Double
    let tint: Color
    let height: CGFloat

    public init(value: Double, tint: Color = .white, height: CGFloat = 6) {
        self.value = min(max(value, 0), 1)
        self.tint = tint
        self.height = height
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule()
                    .fill(tint)
                    .frame(width: value > 0 ? max(proxy.size.height, proxy.size.width * value) : 0)
            }
        }
        .frame(height: height)
        .animation(.snappy(duration: 0.2), value: value)
    }
}

public extension IslandActivity {
    static func level(
        key: String = "level",
        value: Double,
        systemImage: String,
        tint: Color = .white,
        duration: Duration = .milliseconds(1500),
        adjust: ((Double) -> Void)? = nil
    ) -> IslandActivity {
        IslandActivity(key: key, priority: .critical, lifetime: .transient(duration)) {
            Image(systemName: systemImage)
                .contentTransition(.symbolEffect(.replace))
        } trailing: {
            switch LevelStyle(rawValue: IslandSettings.levelStyle.value) ?? .bar {
            case .bar:
                LevelGauge(value: value, tint: tint).frame(width: 56)
            case .ring:
                LevelRing(value: value, tint: tint, lineWidth: 2.5)
                    .frame(width: 18, height: 18)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            case .percent:
                Text(value, format: .percent.precision(.fractionLength(0)))
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        } expanded: {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .frame(width: 32)
                if let adjust {
                    LevelSlider(value: value, tint: tint, change: adjust)
                } else {
                    LevelGauge(value: value, tint: tint)
                }
                Text(value, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .frame(width: 48, alignment: .trailing)
            }
            .frame(maxHeight: .infinity)
        }
        .fitted(to: CardHeight.row)
    }
}
