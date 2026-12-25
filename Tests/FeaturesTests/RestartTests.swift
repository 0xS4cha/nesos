@testable import FeatureCalls
@testable import FeatureMessages
@testable import FeatureNowPlaying
@testable import FeaturePrivacy
@testable import FeatureTimer
@testable import FeatureTransfers
import Foundation
import NesosKit
import SQLite3
import Testing

/// Features are turned off and on again: by hand, and each time the profile changes.
@MainActor
struct RestartTests {
    private let island = IslandController()

    private func context(_ id: FeatureID) -> IslandContext { IslandContext(featureID: id, sink: island) }

    @Test func theTimerStillWorks() async throws {
        let defaults = MemoryDefaults()
        let host = FeatureHost(sink: island, features: [TimerFeature()], defaults: defaults)
        // A feature hears nothing until its task has started, which takes longer on a busy Mac.
        func press(until done: () -> Bool) async throws {
            for _ in 0..<200 where !done() {
                host.commands.first?.perform()
                if !done() { try await Task.sleep(for: .milliseconds(20)) }
            }
            #expect(done())
        }
        for _ in 0..<2 {
            host.setEnabled("timer", true)
            try await press { island.current?.id.feature == "timer" }
            host.setEnabled("timer", false)
            #expect(island.current == nil)
        }
        host.setEnabled("timer", true)
        try await press { island.current != nil }
        try await press { island.current == nil }
        host.setEnabled("timer", false)
    }

    private func snapshot(_ title: String, playing: Bool) -> NowPlayingSnapshot {
        NowPlayingSnapshot(pid: 0, playing: playing, title: title, artist: nil, album: nil, duration: 200, elapsed: 1, rate: 1,
                           timestamp: Date.now.timeIntervalSince1970, artwork: nil)
    }

    @Test func theMusicComesBack() {
        let feature = NowPlayingFeature(), context = context("nowplaying")
        feature.receive(snapshot("One", playing: true), in: context)
        #expect(island.current != nil)
        feature.end()
        context.dismissAll()
        feature.receive(snapshot("One", playing: true), in: context)
        #expect(island.current != nil)
    }

    @Test func aPausedPlayerThatRepeatsItselfLeaves() async throws {
        let key = NowPlayingFeature.hideDelay.key, old = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(old, forKey: key) }
        NowPlayingFeature.hideDelay.value = 1
        let feature = NowPlayingFeature(), context = context("nowplaying")
        feature.receive(snapshot("One", playing: true), in: context)
        for _ in 0..<4 {
            feature.receive(snapshot("One", playing: false), in: context)
            try await Task.sleep(for: .milliseconds(400))
        }
        #expect(island.current == nil)
        feature.end()
    }

    @Test func oldDownloadsDoNotStay() {
        let feature = TransfersFeature(), context = context("transfers")
        func start() -> TransferEvent { .started(id: UUID(), name: "a.zip", url: nil, kind: .downloading, fraction: 0.2, bytes: nil) }
        feature.receive(start(), in: context)
        #expect(island.current != nil)
        feature.end()
        context.dismissAll()
        let second = UUID()
        feature.receive(.started(id: second, name: "b.zip", url: nil, kind: .downloading, fraction: 0, bytes: nil), in: context)
        #expect(island.current != nil)
        feature.receive(.ended(id: second, completed: false), in: context)
        #expect(island.current == nil)
    }

    @Test func theMicrophoneShowsAgain() {
        let model = PrivacyModel(), listening = PrivacySnapshot(microphone: true)
        #expect(model.update(listening))
        #expect(!model.update(listening))
        model.end()
        #expect(model.update(listening))
    }

    @Test func aMicrophoneThatCannotBeMutedDoesNotCondemnTheNext() {
        let calls = CallModel { _ in false }
        calls.toggleMute()
        #expect(!calls.canMute)
        calls.end()
        #expect(calls.canMute)
        let privacy = PrivacyModel { _ in false }
        _ = privacy.update(PrivacySnapshot(microphone: true))
        privacy.toggleMute()
        #expect(!privacy.canMute)
        _ = privacy.update(PrivacySnapshot())
        _ = privacy.update(PrivacySnapshot(microphone: true))
        #expect(privacy.canMute)
    }
}

struct NotificationStoreTests {
    @Test func appsAreKnownWhateverTheCaseOfTheirName() {
        for name in ["com.hnc.discord", "com.hnc.Discord", "com.apple.mobilesms", "net.whatsapp.whatsapp"] {
            #expect(MessagesFeature.shows(name, messagingOnly: true, own: "app.nesos"))
        }
        #expect(!MessagesFeature.shows("com.apple.mail", messagingOnly: true, own: "app.nesos"))
        #expect(MessagesFeature.shows("com.apple.mail", messagingOnly: false, own: "app.nesos"))
        #expect(!MessagesFeature.shows("App.Nesos", messagingOnly: false, own: "app.nesos"))
    }

    /// `texts` are the notifications, in order. Nil is one without a word, such as a new badge.
    private func store(_ texts: [String?]) throws -> String {
        let path = FileManager.default.temporaryDirectory.appending(path: "nesos-tests-\(UUID().uuidString).db").path
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        #expect(sqlite3_open(path, &db) == SQLITE_OK)
        #expect(sqlite3_exec(db, "CREATE TABLE app(app_id INTEGER PRIMARY KEY, identifier TEXT); INSERT INTO app VALUES(1, 'a.b');"
            + "CREATE TABLE record(rec_id INTEGER PRIMARY KEY, app_id INTEGER, data BLOB);", nil, nil, nil) == SQLITE_OK)
        for text in texts {
            let request: [String: Any] = text.map { ["titl": $0, "body": "b"] } ?? [:]
            let data = try PropertyListSerialization.data(fromPropertyList: ["req": request], format: .binary, options: 0)
            let hex = data.map { String(format: "%02x", $0) }.joined()
            #expect(sqlite3_exec(db, "INSERT INTO record(app_id, data) VALUES(1, x'\(hex)')", nil, nil, nil) == SQLITE_OK)
        }
        return path
    }

    @Test func silentNotificationsDoNotBlockTheNext() throws {
        let path = try store(Array(repeating: nil, count: 45) + ["Hello"])
        defer { try? FileManager.default.removeItem(atPath: path) }
        var last: Int64 = 0, titles: [String] = []
        for _ in 0..<4 {
            let news = NotificationStore.news(after: last, in: path)
            last = news.last
            titles += news.notices.map(\.title)
        }
        #expect(titles == ["Hello"])
        #expect(last == 46)
    }

    @Test func aNumberUsedAgainIsRead() throws {
        let path = try store(["One", "Two"])
        defer { try? FileManager.default.removeItem(atPath: path) }
        #expect(NotificationStore.latestID(in: path) == 2)
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        #expect(sqlite3_open(path, &db) == SQLITE_OK)
        sqlite3_exec(db, "DELETE FROM record WHERE rec_id = 2", nil, nil, nil)
        let cleared = NotificationStore.news(after: 2, in: path)
        #expect(cleared.last == 1 && cleared.notices.isEmpty)
    }

    @Test func anUnreadableStoreIsNotAnEmptyOne() throws {
        #expect(NotificationStore.latestID(in: "/nowhere/db") == nil)
        #expect(NotificationStore.news(after: 7, in: "/nowhere/db").last == 7)
        let path = try store([])
        defer { try? FileManager.default.removeItem(atPath: path) }
        #expect(NotificationStore.latestID(in: path) == 0)
    }
}
