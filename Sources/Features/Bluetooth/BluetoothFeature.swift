import CoreBluetooth
import NesosKit
import SwiftUI

public final class BluetoothFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "bluetooth",
        name: "Bluetooth",
        systemImage: "airpods.pro",
        summary: "AirPods and other devices when they connect, with their battery.",
        category: .system,
        tint: .blue,
        enabledByDefault: true
    )

    static let showsDisconnections = Setting.feature("bluetooth", "disconnections", default: false)

    private let monitor = BluetoothMonitor()

    public init() {}

    public var permissions: [Permission] {
        [Permission(
            id: "bluetooth",
            title: "Bluetooth",
            reason: "To show your AirPods and other devices when they connect.",
            systemImage: "dot.radiowaves.right",
            isGranted: { CBManager.authorization == .allowedAlways },
            request: { Permission.openPrivacySettings("Privacy_Bluetooth") }
        )]
    }

    public func run(in context: IslandContext) async {
        for await event in monitor.events() {
            switch event {
            case .connected(let device):
                context.present(.device(device, connected: true))
            case .disconnected(let device) where Self.showsDisconnections.value:
                context.present(.device(device, connected: false))
            case .disconnected:
                break
            }
        }
    }

    public var settingsTexts: [LocalizedStringResource] { ["Also show disconnections"] }

    public func makeSettingsView() -> AnyView? {
        AnyView(BluetoothSettings())
    }
}

private extension IslandActivity {
    static func device(_ device: BluetoothDeviceInfo, connected: Bool) -> Self {
        IslandActivity(
            key: "device",
            priority: .critical,
            lifetime: .transient(.seconds(4)),
            accent: connected ? .blue : nil,
            compactWidth: 64
        ) {
            Image(systemName: device.systemImage)
                .foregroundStyle(connected ? .blue : .secondary)
        } trailing: {
            if connected, let level = device.lowest {
                LevelRing(value: level, tint: .batteryTint(level), lineWidth: 2.5, label: "\(Int(level * 100))")
                    .frame(width: 22, height: 22)
            } else {
                Text(connected ? "On" : "Off")
            }
        } expanded: {
            DeviceDetails(device: device, connected: connected)
        }
        .fitted(to: CardHeight.row)
        .peek { Text(verbatim: device.name) }
        .announcing()
    }
}

private struct DeviceDetails: View {
    let device: BluetoothDeviceInfo
    let connected: Bool

    var body: some View {
        ActivityCard(Text(verbatim: device.name)) {
            CardIcon(systemImage: device.systemImage, tint: connected ? .blue : .gray)
        } detail: {
            Text(connected ? "Connected" : "Disconnected")
        } actions: {
            HStack(spacing: 10) {
                level(device.left, "L")
                level(device.right, "R")
                level(device.single, nil)
                level(device.caseLevel, "Case")
            }
            .fixedSize()
            .padding(.trailing, 4)
            if connected, device.kind.isAudio {
                RoundButton(systemImage: "xmark", help: "Disconnect", size: 34) { BluetoothMonitor.disconnect(device.address) }
            }
        }
    }

    @ViewBuilder
    private func level(_ value: Double?, _ caption: LocalizedStringKey?) -> some View {
        if let value {
            VStack(spacing: 5) {
                LevelRing(value: value, tint: .batteryTint(value), lineWidth: 3.5, label: "\(Int(value * 100))")
                    .frame(width: 40, height: 40)
                if let caption {
                    Text(caption).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct BluetoothSettings: View {
    @AppStorage(BluetoothFeature.showsDisconnections.key)
    private var disconnections = BluetoothFeature.showsDisconnections.defaultValue

    var body: some View {
        Toggle("Also show disconnections", isOn: $disconnections).findable("Also show disconnections")
    }
}
