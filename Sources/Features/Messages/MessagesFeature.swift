import AppKit
import NesosKit
import os
import SwiftUI

public final class MessagesFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "messages",
        name: "Messages",
        systemImage: "message.fill",
        summary: "New messages in the notch, from Messages, WhatsApp, Telegram, Slack and more. Needs Full Disk Access.",
        category: .communication,
        tint: Color(red: 0.2, green: 0.75, blue: 0.35)
    )

    static let showsPreview = Setting.feature("messages", "preview", default: true)
    static let messagingOnly = Setting.feature("messages", "messagingOnly", default: true)

    static let messagingApps: Set<String> = [
        "com.apple.MobileSMS", "net.whatsapp.WhatsApp", "desktop.WhatsApp", "ru.keepcoder.Telegram",
        "org.telegram.desktop", "org.whispersystems.signal-desktop", "com.hnc.Discord",
        "com.tinyspeck.slackmacgap", "com.facebook.archon", "com.facebook.archon.developerID",
        "com.microsoft.teams2", "com.microsoft.teams", "com.apple.FaceTime",
    ]

    static func shows(_ bundleID: String, messagingOnly: Bool, own: String? = Bundle.main.bundleIdentifier) -> Bool {
        guard bundleID.lowercased() != own?.lowercased() else { return false }
        return !messagingOnly || isMessaging(bundleID)
    }

    /// macOS keeps some names in lower case in its database, such as `com.hnc.discord`.
    private static func isMessaging(_ bundleID: String) -> Bool { messagingNames.contains(bundleID.lowercased()) }

    private static let messagingNames = Set(messagingApps.map { $0.lowercased() })

    public init() {}

    public var permissions: [Permission] {
        [Permission(
            id: "fullDiskAccess",
            title: "Full Disk Access",
            reason: "macOS keeps the current Focus and your notifications in protected files.",
            systemImage: "externaldrive.fill",
            isGranted: { NotificationStore.isReadable },
            request: { Permission.openPrivacySettings("Privacy_AllFiles") }
        )]
    }

    public func makeSettingsView() -> AnyView? {
        AnyView(MessagesSettings())
    }

    public func run(in context: IslandContext) async {
        if !NotificationStore.isReadable {
            context.logger.notice("Messages waits for Full Disk Access")
        }
        while !Task.isCancelled, !NotificationStore.isReadable {
            try? await Task.sleep(for: .seconds(5))
        }
        // Without the last number, every old notification would show.
        var latest = await Task.detached { NotificationStore.latestID() }.value
        while latest == nil, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(5))
            latest = await Task.detached { NotificationStore.latestID() }.value
        }
        guard var lastID = latest else { return }
        context.logger.notice("Messages reads notifications after \(lastID)")
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1.5))
            let since = lastID
            let news = await Task.detached { NotificationStore.news(after: since) }.value
            lastID = news.last
            for notice in news.notices {
                context.logger.debug("Notification from \(notice.bundleID, privacy: .public)")
                guard Self.shows(notice.bundleID, messagingOnly: Self.messagingOnly.value) else { continue }
                context.present(.message(notice))
                Feedback.play(.tick)
            }
        }
    }
}

private extension IslandActivity {
    static func message(_ notice: NotificationStore.Notice) -> Self {
        let preview = MessagesFeature.showsPreview.value
        return IslandActivity(
            key: "message",
            priority: .critical,
            lifetime: .transient(.seconds(6))
        ) {
            AppIcon(bundleID: notice.bundleID).frame(width: 20, height: 20).islandHero("message.icon")
        } trailing: {
            Image(systemName: "message.fill")
                .foregroundStyle(.green)
        } expanded: {
            MessageCard(notice: notice, showsPreview: preview)
        }
        .fitted(to: MessageCard.height(for: notice, showsPreview: preview))
        .hero("message.icon") { _ in AppIcon(bundleID: notice.bundleID) }
        .peek {
            HStack(spacing: 6) {
                Text(verbatim: notice.title).fontWeight(.semibold).foregroundStyle(.white)
                if preview { Text(verbatim: notice.body.replacingOccurrences(of: "\n", with: " ")) }
            }
        }
        .announcing()
        .hiddenOnLockScreen()
    }
}

private struct MessageCard: View {
    let notice: NotificationStore.Notice
    let showsPreview: Bool

    /// A short message keeps a short card.
    static func height(for notice: NotificationStore.Notice, showsPreview: Bool) -> CGFloat {
        let isLong = showsPreview && (notice.body.count > 55 || notice.body.contains("\n"))
        return CardHeight.row + (isLong ? 18 : 0) + (notice.subtitle?.isEmpty == false ? 16 : 0)
    }

    var body: some View {
        HStack(spacing: 14) {
            AppIcon(bundleID: notice.bundleID).frame(width: 54, height: 54).islandHero("message.icon")
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: notice.title).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                if let subtitle = notice.subtitle, !subtitle.isEmpty {
                    Text(verbatim: subtitle).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
                }
                Text(verbatim: showsPreview ? notice.body : String(localized: "New message"))
                    .font(.system(size: 13))
                    .foregroundStyle(.ink(.strong))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            CardButton("Open", action: open)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .onTapGesture(perform: open)
    }

    private func open() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: notice.bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

struct AppIcon: View {
    let bundleID: String

    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
        } else {
            Image(systemName: "app.fill").resizable().foregroundStyle(.secondary)
        }
    }
}

private struct MessagesSettings: View {
    @AppStorage(MessagesFeature.showsPreview.key) private var preview = MessagesFeature.showsPreview.defaultValue
    @AppStorage(MessagesFeature.messagingOnly.key) private var messagingOnly = MessagesFeature.messagingOnly.defaultValue

    var body: some View {
        Toggle("Show the message text", isOn: $preview)
        Toggle(isOn: $messagingOnly) {
            Text("Messaging apps only")
            Text("Off: every notification shows in the notch.")
        }
        if !NotificationStore.isReadable {
            LabeledContent("Full Disk Access is needed to read notifications") {
                Button("Open Privacy Settings") { Permission.openPrivacySettings("Privacy_AllFiles") }
            }
        }
    }
}
