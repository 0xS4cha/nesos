import AppKit

public enum AirDrop {
    public static let systemImage = "dot.radiowaves.left.and.right"

    public static func share(_ urls: [URL]) {
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
        NSApplication.shared.activate()
        service.perform(withItems: urls)
    }
}
