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

    public init() {}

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
    }

    static func lowBattery(_ status: BatteryStatus) -> Self {
        IslandActivity(key: lowBatteryKey, priority: .high, accent: .red, compactWidth: textSlot) {
            Text("Low Battery")
        } trailing: {
            BatteryLevel(status: status, tint: .red)
        } expanded: {
            BatteryDetails(status: status, tint: .red)
        }
    }
}

private struct BatteryLevel: View {
    let status: BatteryStatus
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Text("\(status.level)%").foregroundStyle(tint)
            BatteryGlyph(level: Double(status.level) / 100, tint: tint)
                .frame(width: 30, height: 15)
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
