import NesosKit
import SwiftUI

public final class BatteryFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "battery",
        name: "Battery",
        systemImage: "battery.100percent",
        summary: "Charger plugged or unplugged, fully charged, and a warning when the battery is low.",
        category: .system,
        tint: Color(red: 0.35, green: 0.8, blue: 0.4),
        enabledByDefault: true
    )

    static let lowThreshold = Setting.feature("battery", "lowThreshold", default: 20)
    static let announcesFullCharge = Setting.feature("battery", "fullCharge", default: true)

    private let model = BatteryModel()

    public init() {}

    public func makeHomeTiles() -> [HomeTile] {
        guard model.status != nil else { return [] }
        return [HomeTile(id: "battery", title: String(localized: "Battery"), systemImage: "battery.100percent") { [model] size in
            BatteryTile(model: model, size: size)
        }]
    }

    public func makeSettingsView() -> AnyView? {
        AnyView(BatterySettings())
    }

    public func run(in context: IslandContext) async {
        var previous: BatteryStatus?
        for await status in BatteryMonitor.updates() {
            if let previous {
                if previous.isPluggedIn != status.isPluggedIn {
                    context.present(.powerSourceChanged(status))
                } else if status.isPluggedIn, status.level >= 100, previous.level < 100, Self.announcesFullCharge.value {
                    context.present(.fullyCharged(status))
                }
            }
            if status.level <= Self.lowThreshold.value, !status.isPluggedIn {
                context.present(.lowBattery(status))
            } else {
                context.dismiss(IslandActivity.lowBatteryKey)
            }
            previous = status
            model.status = status
        }
        model.status = nil
    }
}

@MainActor
@Observable
private final class BatteryModel {
    var status: BatteryStatus?
}

private struct BatteryTile: View {
    let model: BatteryModel
    let size: HomeTile.Size

    var body: some View {
        if let status = model.status {
            let tint: Color = status.isPluggedIn ? .green : status.level <= BatteryFeature.lowThreshold.value ? .red : .white
            TileFace(
                systemImage: status.isPluggedIn ? "bolt.fill" : "battery.75percent", tint: tint, title: Text("Battery"),
                detail: size == .wide ? Text(status.isCharging ? "Charging" : status.isPluggedIn ? "Plugged in" : "On Battery") : nil
            ) {
                HStack(spacing: 8) {
                    Text(Double(status.level) / 100, format: .percent.precision(.fractionLength(0)))
                    if size == .wide {
                        Spacer(minLength: 4)
                        BatteryGlyph(level: Double(status.level) / 100, tint: tint).frame(width: 44, height: 20)
                    }
                }
            }
        }
    }
}

private extension IslandActivity {
    static let lowBatteryKey = "low"
    static let textSlot: CGFloat = 96

    static func powerSourceChanged(_ status: BatteryStatus) -> Self {
        let tint: Color = status.isPluggedIn ? .green : .white
        return IslandActivity(
            key: "power",
            priority: .critical,
            lifetime: .transient(.seconds(3)),
            accent: status.isPluggedIn ? .green : nil,
            compactWidth: textSlot
        ) {
            Text(status.isPluggedIn ? "Charging" : "On Battery")
        } trailing: {
            BatteryLevel(status: status, tint: tint)
        } expanded: {
            BatteryDetails(status: status, tint: tint)
        }
        .batteryHero(status, tint: tint)
        .arriving(with: status.isPluggedIn ? .wave : nil)
    }

    static func fullyCharged(_ status: BatteryStatus) -> Self {
        IslandActivity(
            key: "full",
            priority: .critical,
            lifetime: .transient(.seconds(4)),
            accent: .green,
            compactWidth: textSlot
        ) {
            Text("Fully Charged")
        } trailing: {
            BatteryLevel(status: status, tint: .green)
        }
        .arriving(with: .wave)
    }

    static func lowBattery(_ status: BatteryStatus) -> Self {
        IslandActivity(key: lowBatteryKey, priority: .high, accent: .red, compactWidth: textSlot) {
            Text("Low Battery")
        } trailing: {
            BatteryLevel(status: status, tint: .red)
        } expanded: {
            BatteryDetails(status: status, tint: .red)
        }
        .batteryHero(status, tint: .red)
        .bubble { BatteryGlyph(level: Double(status.level) / 100, tint: .red).frame(width: 20, height: 10) }
        .arriving(with: .shake)
    }
}

private extension IslandActivity {
    func batteryHero(_ status: BatteryStatus, tint: Color) -> Self {
        hero("battery.glyph") { _ in BatteryGlyph(level: Double(status.level) / 100, tint: tint) }
    }
}

/// Fills up from empty when it appears on a charger.
private struct FillingBattery: View {
    let status: BatteryStatus
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFull = false

    var body: some View {
        BatteryGlyph(level: isFull || !status.isPluggedIn || reduceMotion ? Double(status.level) / 100 : 0, tint: tint)
            .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.75).delay(0.15)) { isFull = true } }
    }
}

private struct BatteryLevel: View {
    let status: BatteryStatus
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Text("\(status.level)%").foregroundStyle(tint)
            FillingBattery(status: status, tint: tint)
                .frame(width: 30, height: 15)
                .islandHero("battery.glyph")
        }
    }
}

struct BatteryGlyph: View {
    let level: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let nub = proxy.size.width * 0.08
            let body = CGSize(width: proxy.size.width - nub - 1, height: proxy.size.height)
            let radius = body.height * 0.32
            HStack(spacing: 1) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(tint.opacity(0.25))
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(tint)
                        .frame(width: max(radius * 2, body.width * min(max(level, 0), 1)))
                }
                .frame(width: body.width, height: body.height)
                .clipShape(.rect(cornerRadius: radius, style: .continuous))
                Capsule()
                    .fill(tint.opacity(0.4))
                    .frame(width: nub, height: body.height * 0.4)
            }
        }
    }
}

private struct BatteryDetails: View {
    let status: BatteryStatus
    let tint: Color

    var body: some View {
        HStack(spacing: 22) {
            BatteryGlyph(level: Double(status.level) / 100, tint: tint)
                .frame(width: 92, height: 42)
                .islandHero("battery.glyph")
            VStack(alignment: .leading, spacing: 2) {
                Text("\(status.level)%")
                    .font(.system(size: 38, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                Text(caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var caption: LocalizedStringKey {
        switch (status.isPluggedIn, status.isCharging) {
        case (true, true): "Charging"
        case (true, false): "Plugged in, not charging"
        default: "On battery"
        }
    }
}

private struct BatterySettings: View {
    @AppStorage(BatteryFeature.lowThreshold.key) private var threshold = BatteryFeature.lowThreshold.defaultValue
    @AppStorage(BatteryFeature.announcesFullCharge.key) private var fullCharge = BatteryFeature.announcesFullCharge.defaultValue

    var body: some View {
        Picker("Low battery warning", selection: $threshold) {
            ForEach([10, 15, 20, 30], id: \.self) { Text("\($0)%").tag($0) }
        }
        Toggle("Tell me when fully charged", isOn: $fullCharge)
    }
}
