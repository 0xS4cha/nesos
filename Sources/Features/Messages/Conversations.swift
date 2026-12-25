import Foundation
import NesosKit
import Observation

/// The last messages of one person or group, in one app.
nonisolated struct Conversation: Identifiable, Equatable, Sendable {
    struct Message: Identifiable, Equatable, Sendable {
        let id: Int
        let sender: String
        let text: String
        let date: Date
    }

    static let kept = 3

    let id: String
    let bundleID: String
    /// The group or the channel, when there is one.
    let group: String?
    /// The last ones, oldest first.
    fileprivate(set) var messages: [Message]
    /// How many came since its app was last in front, even those no longer kept.
    fileprivate(set) var count: Int

    /// What to show in the notch: those seen in the app do not come back with a new one.
    var news: [Message] { messages.suffix(max(count, 1)) }

    var last: Message { messages[messages.count - 1] }
    var title: String { group ?? last.sender }

    /// In a group, who writes matters as much as what.
    func line(_ message: Message) -> String {
        let text = message.text.replacingOccurrences(of: "\n", with: " ")
        return group == nil || message.sender.isEmpty ? text : "\(message.sender): \(text)"
    }

    static func id(of notice: NotificationStore.Notice) -> String {
        "\(notice.bundleID.lowercased())\n\(group(of: notice) ?? notice.title)"
    }

    static func group(of notice: NotificationStore.Notice) -> String? {
        notice.subtitle.flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// What came lately, in memory only: nothing is written to disk.
@MainActor
@Observable
final class Conversations {
    static let maximum = 20

    /// The last to speak comes first.
    private(set) var list: [Conversation] = []
    /// The card of a new message gave way to the whole list.
    var showsAll = false
    @ObservationIgnored private var nextID = 0

    @discardableResult
    func add(_ notice: NotificationStore.Notice, at date: Date = .now) -> Conversation {
        let id = Conversation.id(of: notice)
        var conversation = list.first { $0.id == id }
            ?? Conversation(id: id, bundleID: notice.bundleID, group: Conversation.group(of: notice), messages: [], count: 0)
        conversation.messages.append(.init(id: nextID, sender: notice.title, text: notice.body, date: date))
        conversation.messages = conversation.messages.suffix(Conversation.kept)
        conversation.count += 1
        nextID += 1
        list.removeAll { $0.id == id }
        list = [conversation] + list.prefix(Self.maximum - 1)
        return conversation
    }

    /// Its app came to the front: what was there has been seen. The page keeps it.
    func seen(in bundleID: String) {
        for index in list.indices where list[index].bundleID.lowercased() == bundleID.lowercased() { list[index].count = 0 }
    }

    func remove(_ id: Conversation.ID) { list.removeAll { $0.id == id } }

    func clear() {
        list = []
        showsAll = false
    }
}
