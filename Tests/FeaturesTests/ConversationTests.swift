@testable import FeatureMessages
import Foundation
@testable import NesosKit
import Testing

@MainActor
struct ConversationTests {
    private func notice(_ title: String, _ body: String, in group: String? = nil, app: String = "com.apple.MobileSMS") -> NotificationStore.Notice {
        .init(id: 0, bundleID: app, title: title, subtitle: group, body: body)
    }

    @Test func messagesAreGroupedByConversation() {
        let conversations = Conversations()
        for body in ["one", "two", "three", "four"] { conversations.add(notice("Léa", body)) }
        conversations.add(notice("Tom", "hello"))
        conversations.add(notice("Léa", "elsewhere", app: "net.whatsapp.WhatsApp"))
        conversations.add(notice("Léa", "five"))
        #expect(conversations.list.map(\.title) == ["Léa", "Léa", "Tom"])
        let lea = conversations.list[0]
        #expect(lea.count == 5 && lea.messages.map(\.text) == ["three", "four", "five"])
    }

    @Test func aGroupIsOneConversationWhoeverWrites() {
        let conversations = Conversations()
        conversations.add(notice("Léa", "hi", in: "Holidays"))
        let group = conversations.add(notice("Tom", "hey", in: "Holidays"))
        #expect(conversations.list.count == 1 && group.title == "Holidays")
        #expect(group.messages.map(group.line) == ["Léa: hi", "Tom: hey"])
        #expect(conversations.add(notice("Léa", "just us", in: "")).group == nil)
    }

    @Test func whatWasSeenInTheAppIsNotNews() {
        let conversations = Conversations()
        for body in ["one", "two"] { conversations.add(notice("Léa", body)) }
        conversations.seen(in: "com.apple.mobilesms")
        #expect(conversations.list[0].count == 0 && conversations.list[0].messages.count == 2)
        let lea = conversations.add(notice("Léa", "three"))
        #expect(lea.count == 1 && lea.news.map(\.text) == ["three"] && lea.messages.count == 3)
    }

    @Test func oldConversationsLeave() {
        let conversations = Conversations()
        for index in 0..<(Conversations.maximum + 4) { conversations.add(notice("\(index)", "hi")) }
        #expect(conversations.list.count == Conversations.maximum && conversations.list.last?.title == "4")
    }

    @Test func thePageOutlivesTheNotification() {
        let island = IslandController(), feature = MessagesFeature()
        let context = IslandContext(featureID: "messages", sink: island)
        #expect(feature.isPageIdle)
        feature.receive(notice("Léa", "hi"), in: context)
        #expect(island.current?.activity.key == "message")
        context.dismiss("message")
        #expect(feature.conversations.list.count == 1)
    }
}
