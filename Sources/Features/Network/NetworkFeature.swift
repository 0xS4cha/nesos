import CoreLocation
import NesosKit
import SwiftUI

public final class NetworkFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "network",
        name: "Wi-Fi & VPN",
        systemImage: "wifi",
        summary: "When you go offline, join a network, or a VPN connects.",
        category: .system,
        tint: .cyan
    )

    static let showsVPN = Setting.feature("network", "vpn", default: true)

    public init() {}

    public func run(in context: IslandContext) async {
        var previous: NetworkState?
        for await state in NetworkMonitor.updates() {
            defer { previous = state }
            guard let previous, previous != state else { continue }
            if previous.link != state.link || (state.link != .offline && previous.ssid != state.ssid) {
                context.present(.link(state))
            } else if previous.isVPN != state.isVPN, Self.showsVPN.value {
                context.present(.vpn(on: state.isVPN))
            }
        }
    }

    public var settingsTexts: [LocalizedStringResource] { ["Show VPN connections", "Show network names"] }

    public func makeSettingsView() -> AnyView? {
        AnyView(NetworkSettings())
    }

    public var permissions: [Permission] {
        [Permission(
            id: "location",
            title: "Location",
            reason: "macOS shows Wi-Fi names only to apps allowed to use Location.",
            systemImage: "location.fill",
            isGranted: { [location] in location.isAuthorized },
            request: { [location] in location.request() }
        )]
    }

    private let location = LocationAccess()
}

private extension IslandActivity {
    static func link(_ state: NetworkState) -> Self {
        let (title, symbol, tint): (String, String, Color) = switch state.link {
        case .offline: (String(localized: "Offline"), "wifi.slash", .red)
        case .wifi: (state.ssid ?? String(localized: "Wi-Fi"), "wifi", .green)
        case .hotspot: (state.ssid ?? String(localized: "Personal Hotspot"), "personalhotspot", .green)
        case .ethernet: (String(localized: "Ethernet"), "network", .green)
        case .other: (String(localized: "Connected"), "network", .green)
        }
        return IslandActivity(
            key: "network",
            priority: .critical,
            lifetime: .transient(.seconds(3)),
            accent: tint,
            compactWidth: 110
        ) {
            Image(systemName: symbol).foregroundStyle(tint)
        } trailing: {
            Text(state.link == .offline ? "Offline" : "Connected")
        }
        .peek { Text(verbatim: title) }
        .announcing(state.link != .offline && title != String(localized: "Connected"))
    }

    static func vpn(on: Bool) -> Self {
        IslandActivity(
            key: "network",
            priority: .critical,
            lifetime: .transient(.seconds(3)),
            accent: on ? .blue : nil,
            compactWidth: 90
        ) {
            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill").foregroundStyle(on ? .blue : .secondary)
                Text("VPN")
            }
        } trailing: {
            Text(on ? "Connected" : "Off")
        }
    }
}

private struct NetworkSettings: View {
    @AppStorage(NetworkFeature.showsVPN.key) private var vpn = NetworkFeature.showsVPN.defaultValue
    @State private var location = LocationAccess()

    var body: some View {
        Toggle("Show VPN connections", isOn: $vpn).findable("Show VPN connections")
        if !location.isAuthorized {
            LabeledContent("Show network names") {
                Button("Allow Location") { location.request() }
            }
            .findable("Show network names")
        }
    }
}

@Observable
final class LocationAccess: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private(set) var isAuthorized = false

    override init() {
        super.init()
        manager.delegate = self
        isAuthorized = Self.authorized(manager.authorizationStatus)
    }

    func request() {
        manager.requestWhenInUseAuthorization()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let authorized = Self.authorized(manager.authorizationStatus)
        Task { @MainActor in self.isAuthorized = authorized }
    }

    nonisolated private static func authorized(_ status: CLAuthorizationStatus) -> Bool {
        status == .authorizedAlways || status == .authorized
    }
}
