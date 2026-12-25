import Foundation
@testable import NesosKit
import Testing

@MainActor
struct SettingsBackupTests {
    private let defaults = MemoryDefaults()
    private let host: FeatureHost
    private let store: ProfileStore

    private final class Keeper: IslandFeature {
        let descriptor = FeatureDescriptor(id: "keeper", name: "Keeper", systemImage: "circle", enabledByDefault: true)
        var backup: Data? { Data(#"{"a":1}"#.utf8) }
        func run(in context: IslandContext) async {}
    }

    init() {
        host = FeatureHost(sink: IslandController(), features: [Keeper()], defaults: defaults)
        store = ProfileStore(host: host, defaults: defaults)
    }

    @Test func everythingComesBackOnAnotherMac() throws {
        defaults.set("glass", forKey: IslandSettings.look.key)
        defaults.set(500.0, forKey: IslandSettings.expandedWidth.key)
        defaults.set(["timer.toggle": "17:6144"], forKey: "shortcuts")
        defaults.set(false, forKey: "feature.nowplaying.lyrics")
        let work = store.add(.work)
        host.setEnabled("keeper", false)
        let data = try SettingsBackup(of: host, profiles: store, defaults: defaults).data()

        let other = MemoryDefaults()
        other.set(false, forKey: IslandSettings.peeks.key)
        let read = try SettingsBackup(reading: data)
        #expect(!read.isOneProfile)
        try read.replaceAll(in: other)
        #expect(other.string(forKey: IslandSettings.look.key) == "glass")
        #expect(other.object(forKey: IslandSettings.expandedWidth.key) as? Double == 500)
        #expect(other.object(forKey: "shortcuts") as? [String: String] == ["timer.toggle": "17:6144"])
        #expect(other.object(forKey: "feature.nowplaying.lyrics") as? Bool == false)
        #expect(other.object(forKey: IslandSettings.peeks.key) == nil, "back to its default, as on the first Mac")
        #expect(other.data(forKey: SettingsBackup.pendingKey("keeper")).flatMap { try? JSONDecoder().decode([String: Int].self, from: $0) } == ["a": 1])

        let otherHost = FeatureHost(sink: IslandController(), features: [Keeper()], defaults: other)
        #expect(!otherHost.isEnabled("keeper"))
        #expect(ProfileStore(host: otherHost, defaults: other).profiles.map(\.id) == ["main", work.id])
    }

    @Test func nothingPrivateIsInTheFile() throws {
        for key in SettingsBackup.staying { defaults.set("PRIVATE", forKey: key) }
        let data = try SettingsBackup(of: host, profiles: ProfileStore(host: host, defaults: MemoryDefaults()), defaults: defaults).data()
        #expect(!String(decoding: data, as: UTF8.self).contains("PRIVATE"))
        #expect(SettingsBackup.travelling.isDisjoint(with: SettingsBackup.staying))
    }

    @Test func aProfileIsSharedAlone() throws {
        defaults.set("glass", forKey: IslandSettings.look.key)
        defaults.set("Bob", forKey: "feature.companion.name")
        store.update("main") { $0.focus = "com.apple.focus.work" }
        let data = try SettingsBackup(sharing: store.current[0]).data()
        #expect(!String(decoding: data, as: UTF8.self).contains("Bob"))
        let read = try SettingsBackup(reading: data)
        #expect(read.isOneProfile && read.profiles[0].focus == nil)
        let added = store.add(read.profiles[0])
        #expect(store.profiles.count == 2 && added.id != "main" && added.name == "Main 2" && store.activeID == "main")
        #expect(added.settings[IslandSettings.look.key] == "glass")
    }

    @Test func aStrangeFileDoesNoHarm() throws {
        for text in ["", "[]", "{}", #"{"nesos":1}"#, #"{"settings":{"island.look":"glass"}}"#] {
            #expect(throws: SettingsBackup.Failure.notNesos) { try SettingsBackup(reading: Data(text.utf8)) }
        }
        #expect(throws: SettingsBackup.Failure.tooRecent) { try SettingsBackup(reading: Data(#"{"nesos":2}"#.utf8)) }
        let read = try SettingsBackup(reading: Data(#"""
        {"nesos":1,"settings":{"island.expandedWidth":90000,"island.look":"glass","feature.clipboard.pinned":["x"],"other":1,"island.peeks":null},
         "profiles":[{"id":"a"},{"id":"b","name":"B","symbol":"x","enabled":[],"disabled":[],"settings":{"island.look":"glass","shortcuts":"x"}}]}
        """#.utf8))
        #expect(Set(read.settings.keys) == ["island.expandedWidth", "island.look"])
        #expect(read.settings["island.expandedWidth"] as? Double == 640)
        #expect(read.profiles.map(\.id) == ["b"] && read.profiles[0].settings == ["island.look": "glass"])
    }

    /// A new setting must be put in one of the lists: exported, or left on this Mac.
    /// Away from the main actor: reading all the code would hold up the other tests.
    @Test @concurrent nonisolated func everySettingHasItsPlace() async throws {
        let sources = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources").standardized
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        let code = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined()
        var keys = Set(code.matches(of: /Setting\(key: "([^"]+)"/).map { String($0.1) })
        keys.formUnion(code.matches(of: /Setting\.feature\("([^"]+)", "([^"]+)"/).map { "feature.\($0.1).\($0.2)" })
        for match in code.matches(of: /\.feature\(FeatureID\(agent\.rawValue\), "([^"]+)"/) { keys.formUnion(["feature.claude.\(match.1)", "feature.codex.\(match.1)"]) }
        keys.formUnion(code.matches(of: /Key = "((?:feature|host|profiles)\.[^"]+)"/).map { String($0.1) })
        #expect(keys.count > 70)
        let known = SettingsBackup.travelling.union(SettingsBackup.staying)
        #expect(keys.subtracting(known).isEmpty, "to put in SettingsBackup: \(keys.subtracting(known).sorted())")
        #expect(known.subtracting(keys).isEmpty, "no longer used: \(known.subtracting(keys).sorted())")
    }
}
