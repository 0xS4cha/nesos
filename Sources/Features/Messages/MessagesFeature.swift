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

    let conversations = Conversations()

    public init() {}

    public func makeHomeWidget() -> AnyView? {
        AnyView(MessagesPage(conversations: conversations))
    }

    public var pageHeight: CGFloat? { MessagesPage.height(for: conversations.list, showsText: Self.showsPreview.value) }

    /// Nothing to read, or someone else may be reading.
    public var isPageIdle: Bool { conversations.list.isEmpty || ScreenLock.isLocked }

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

    public var settingsTexts: [LocalizedStringResource] { ["Show the message text", "Messaging apps only"] }

    public func makeSettingsView() -> AnyView? {
        AnyView(MessagesSettings())
    }

    func receive(_ notice: NotificationStore.Notice, in context: IslandContext) {
        conversations.showsAll = false
        context.present(.message(conversations.add(notice), among: conversations))
        Feedback.play(.tick)
    }

    public func run(in context: IslandContext) async {
        let watch = Task { [conversations] in
            for await app in NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.didActivateApplicationNotification)
                .compactMap({ ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier }) {
                conversations.seen(in: app)
            }
        }
        defer {
            watch.cancel()
            conversations.clear()
        }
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
                receive(notice, in: context)
            }
        }
    }
}

private extension IslandActivity {
    static func message(_ conversation: Conversation, among conversations: Conversations) -> Self {
        let showsText = MessagesFeature.showsPreview.value
        let bundleID = conversation.bundleID
        return IslandActivity(
            key: "message",
            priority: .critical,
            lifetime: .transient(.seconds(6))
        ) {
            AppIcon(bundleID: bundleID).frame(width: 20, height: 20).islandHero("message.icon")
        } trailing: {
            if conversation.count > 1 {
                CountBadge(count: conversation.count)
            } else {
                Image(systemName: "message.fill")
                    .foregroundStyle(.green)
            }
        } expanded: {
            MessageFace(conversation: conversation, conversations: conversations, showsText: showsText)
        }
        .fitted(to: conversations.showsAll ? MessagesPage.height(for: conversations.list, showsText: showsText)
            : MessageCard.height(for: conversation, showsText: showsText))
        .hero("message.icon") { _ in AppIcon(bundleID: bundleID) }
        .peek {
            HStack(spacing: 6) {
                Text(verbatim: conversation.title).fontWeight(.semibold).foregroundStyle(.white)
                if showsText { Text(verbatim: conversation.line(conversation.last)) }
            }
        }
        .announcing()
        .hiddenOnLockScreen()
    }
}

private extension Conversation {
    @MainActor
    func open() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    @MainActor static var hiddenText: String { String(localized: "New message") }
}

private struct CountBadge: View {
    let count: Int

    var body: some View {
        Text(verbatim: "\(count)")
            .font(.system(size: 11, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(.black)
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background(.green, in: .capsule)
            .accessibilityLabel(Text("\(count) messages"))
    }
}

/// The new message, then all of them when asked.
private struct MessageFace: View {
    let conversation: Conversation
    let conversations: Conversations
    let showsText: Bool

    var body: some View {
        if conversations.showsAll {
            MessagesPage(conversations: conversations)
        } else {
            MessageCard(conversation: conversation, conversations: conversations, showsText: showsText)
        }
    }
}

private struct MessageCard: View {
    let conversation: Conversation
    let conversations: Conversations
    let showsText: Bool

    /// A short message keeps a short card.
    static func height(for conversation: Conversation, showsText: Bool) -> CGFloat {
        let isLong = conversation.last.text.count > 55 || conversation.last.text.contains("\n")
        let lines = !showsText ? 0 : conversation.news.count > 1 ? conversation.news.count - 1 : isLong ? 1 : 0
        return CardHeight.row + CGFloat(lines) * 18
    }

    var body: some View {
        HStack(spacing: 14) {
            AppIcon(bundleID: conversation.bundleID).frame(width: 54, height: 54).islandHero("message.icon")
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: conversation.title).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                    if conversation.count > 1 { CountBadge(count: conversation.count) }
                }
                Group {
                    if !showsText {
                        Text(verbatim: Conversation.hiddenText)
                    } else if conversation.news.count > 1 {
                        ForEach(conversation.news) { message in
                            Text(verbatim: conversation.line(message))
                                .foregroundStyle(.ink(message.id == conversation.last.id ? .strong : .quiet))
                                .lineLimit(1)
                        }
                    } else {
                        Text(verbatim: conversation.group == nil ? conversation.last.text : conversation.line(conversation.last)).lineLimit(2)
                    }
                }
                .font(.system(size: 13))
                .foregroundStyle(.ink(.strong))
                .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if conversations.list.count > 1 {
                RoundButton(systemImage: "list.bullet", help: "All the last messages", size: 32) { conversations.showsAll = true }
            }
            CardButton("Open", action: open)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .onTapGesture(perform: open)
    }

    private func open() {
        conversation.open()
        conversations.remove(conversation.id)
    }
}

private struct MessagesPage: View {
    let conversations: Conversations
    @AppStorage(MessagesFeature.showsPreview.key) private var showsText = MessagesFeature.showsPreview.defaultValue

    private static let spacing: CGFloat = 4

    static func height(for list: [Conversation], showsText: Bool) -> CGFloat {
        let rows = list.reduce(0) { $0 + ConversationRow.height(for: $1, showsText: showsText) }
        return CardHeight.list(1, rowHeight: rows + CGFloat(max(list.count - 1, 0)) * spacing, spacing: 0, padding: 6)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Self.spacing) {
                ForEach(conversations.list) { conversation in
                    ConversationRow(conversation: conversation, showsText: showsText) { conversations.remove(conversation.id) }
                        .contextMenu {
                            Button("Remove") { conversations.remove(conversation.id) }
                            Button("Remove All", action: conversations.clear)
                        }
                        .transition(.opacity)
                }
            }
            .padding(.vertical, 6)
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .animation(.snappy(duration: 0.25), value: conversations.list.map(\.id))
    }
}

private struct ConversationRow: View {
    let conversation: Conversation
    let showsText: Bool
    let remove: () -> Void
    @State private var isHovering = false

    static func height(for conversation: Conversation, showsText: Bool) -> CGFloat {
        44 + (showsText ? CGFloat(conversation.messages.count - 1) * 16 : 0)
    }

    var body: some View {
        Button {
            conversation.open()
            remove()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                AppIcon(bundleID: conversation.bundleID).frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(verbatim: conversation.title).font(.system(size: 13, weight: .semibold))
                        if conversation.count > 1 { CountBadge(count: conversation.count).scaleEffect(0.85) }
                    }
                    .frame(height: 16)
                    if showsText {
                        ForEach(conversation.messages) { message in
                            Text(verbatim: conversation.line(message)).frame(height: 15)
                        }
                    } else {
                        Text(verbatim: Conversation.hiddenText).frame(height: 15)
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(.ink(.strong))
                .lineLimit(1)
                Spacer(minLength: 8)
                if isHovering {
                    Button(action: remove) {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.ink(.soft)).frame(width: 18, height: 18)
                            .background(.surface(.control), in: .circle).contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .help("Remove")
                } else {
                    Text(conversation.last.date, format: .dateTime.hour().minute()).font(.system(size: 10)).foregroundStyle(.ink(.quiet))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(height: Self.height(for: conversation, showsText: showsText), alignment: .top)
            .background(.surface(isHovering ? .control : .card), in: .rect(cornerRadius: Corner.row, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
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
        Toggle("Show the message text", isOn: $preview).findable("Show the message text")
        Toggle(isOn: $messagingOnly) {
            Text("Messaging apps only")
            Text("Off: every notification shows in the notch.")
        }
        .findable("Messaging apps only")
        Text("The last messages wait on a page of the island, grouped by conversation. They stay in memory: nothing is saved, and the page is gone while the Mac is locked.")
            .font(.caption)
            .foregroundStyle(.secondary)
        if !NotificationStore.isReadable {
            LabeledContent("Full Disk Access is needed to read notifications") {
                Button("Open Privacy Settings") { Permission.openPrivacySettings("Privacy_AllFiles") }
            }
        }
    }
}
