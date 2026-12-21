import CFNetwork
import CoreWLAN
import Foundation
import Network

nonisolated struct NetworkState: Equatable, Sendable {
    enum Link: Sendable { case offline, wifi, hotspot, ethernet, other }

    var link: Link
    var ssid: String?
    var isVPN: Bool
}

nonisolated enum NetworkMonitor {
    static func updates() -> AsyncStream<NetworkState> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in
                continuation.yield(state(for: path))
            }
            monitor.start(queue: DispatchQueue(label: "app.nesos.network"))
            continuation.onTermination = { _ in monitor.cancel() }
        }
    }

    private static func state(for path: NWPath) -> NetworkState {
        let link: NetworkState.Link = if path.status != .satisfied {
            .offline
        } else if path.usesInterfaceType(.wifi) {
            path.isExpensive ? .hotspot : .wifi
        } else if path.usesInterfaceType(.wiredEthernet) {
            .ethernet
        } else {
            .other
        }
        return NetworkState(
            link: link,
            ssid: link == .wifi || link == .hotspot ? CWWiFiClient.shared().interface()?.ssid() : nil,
            isVPN: link != .offline && isVPNActive()
        )
    }

    private static func isVPNActive() -> Bool {
        guard let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any],
              let scoped = settings["__SCOPED__"] as? [String: Any] else { return false }
        return scoped.keys.contains { name in
            ["tap", "tun", "ppp", "ipsec", "utun"].contains { name.hasPrefix($0) }
        }
    }
}
