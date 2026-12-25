import SwiftUI

public struct Permission: Identifiable {
    public let id: String
    public let title: LocalizedStringResource
    public let reason: LocalizedStringKey
    public let systemImage: String
    public let isGranted: @MainActor () -> Bool
    public let request: @MainActor () -> Void

    public init(
        id: String,
        title: LocalizedStringResource,
        reason: LocalizedStringKey,
        systemImage: String,
        isGranted: @escaping @MainActor () -> Bool,
        request: @escaping @MainActor () -> Void
    ) {
        self.id = id
        self.title = title
        self.reason = reason
        self.systemImage = systemImage
        self.isGranted = isGranted
        self.request = request
    }

    public static func openPrivacySettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
