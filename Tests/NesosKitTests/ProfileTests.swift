import Foundation
@testable import NesosKit
import Testing

@MainActor
struct ProfileTests {
    final class Plain: IslandFeature {
        let descriptor: FeatureDescriptor
        var starts = 0

        init(_ id: FeatureID, on: Bool) {
            descriptor = FeatureDescriptor(id: id, name: "Plain", systemImage: "circle", enabledByDefault: on)
        }

        func run(in context: IslandContext) async {
            starts += 1
            await untilCancelled()
        }
    }

    private let defaults: UserDefaults
    private let host: FeatureHost

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "nesos-tests-\(UUID().uuidString)"))
        host = FeatureHost(sink: IslandController(), features: [Plain("messages", on: true), Plain("timer", on: true), Plain("stats", on: false)], defaults: defaults)
        host.startEnabled()
    }

    private func store() -> ProfileStore { ProfileStore(host: host, defaults: defaults) }

    @Test func eachProfileKeepsItsOwnChoices() {
        let store = store()
        let work = store.add(.work)
        host.setEnabled("stats", true)
        defaults.set("glass", forKey: IslandSettings.look.key)

        store.activate(work.id)
        #expect(!host.isEnabled("stats"))
        #expect(defaults.string(forKey: IslandSettings.look.key) == nil)
        host.setEnabled("timer", false)

        store.activate("main")
        #expect(host.running == ["messages", "timer", "stats"])
        #expect(defaults.string(forKey: IslandSettings.look.key) == "glass")

        store.activate(work.id)
        #expect(host.running == ["messages"])
    }

    @Test func presentationHidesWhatIsPrivate() {
        let store = store()
        store.activate(store.add(.presentation).id)
        #expect(!host.isEnabled("messages"))
        #expect(host.isEnabled("timer"))
    }

    @Test func aRunningFeatureIsNotRestarted() async {
        let store = store()
        let work = store.add(.work)
        await Task.yield()
        store.activate(work.id)
        await Task.yield()
        #expect((host.features[1] as? Plain)?.starts == 1)
    }

    @Test func theFocusBringsItsProfileThenLeaves() {
        let store = store()
        let work = store.add(.work), other = store.add(.personal)
        store.update(work.id) { $0.focus = "focus.work" }
        store.activate(other.id)
        store.focusChanged(to: "focus.work")
        #expect(store.activeID == work.id)
        store.focusChanged(to: nil)
        #expect(store.activeID == other.id)
    }

    @Test func aFocusThatEndsWhileNesosIsClosedIsNoticed() {
        let first = store()
        let work = first.add(.work)
        first.update(work.id) { $0.focus = "focus.work" }
        first.focusChanged(to: "focus.work")
        #expect(first.activeID == work.id)
        let second = store()
        second.focusChanged(to: nil)
        #expect(second.activeID == "main")
    }

    @Test func aChoiceMadeByHandWins() {
        let store = store()
        let work = store.add(.work), other = store.add(.personal)
        store.update(work.id) { $0.focus = "focus.work" }
        store.focusChanged(to: "focus.work")
        store.activate(other.id)
        store.focusChanged(to: "focus.work")
        #expect(store.activeID == other.id, "The same Focus, read again")
        store.focusChanged(to: nil)
        #expect(store.activeID == other.id)
    }

    @Test func theWayBackSurvivesARestart() {
        let first = store()
        let work = first.add(.work)
        first.update(work.id) { $0.focus = "focus.work" }
        first.focusChanged(to: "focus.work")
        let second = store()
        #expect(second.activeID == work.id)
        second.focusChanged(to: "focus.work")
        second.focusChanged(to: nil)
        #expect(second.activeID == "main")
    }

    @Test func oneFocusTurnsOnOneProfile() {
        let store = store()
        let a = store.add(.work), b = store.add(.personal)
        store.update(a.id) { $0.focus = "x" }
        store.update(b.id) { $0.focus = "x" }
        #expect(store.profiles.compactMap(\.focus).count == 1)
    }

    @Test func removingTheActiveProfileFallsBack() {
        let store = store()
        let work = store.add(.work)
        store.activate(work.id)
        store.remove(work.id)
        #expect(store.activeID == "main")
        store.remove("main")
        #expect(store.profiles.count == 1)
        #expect(store.add(.work).name != store.add(.work).name)
    }
}

struct PageArrangementTests {
    @Test func movedPagesComeFirst() {
        let arrangement = PageArrangement(order: "c\ngone\na", hidden: "b", shown: "")
        #expect(arrangement.sorted(["a", "b", "c", "d"]) == ["c", "a", "b", "d"])
        #expect(arrangement.visible(["a", "b", "c", "d"]) == ["c", "a", "d"])
        #expect(PageArrangement(order: "", hidden: "", shown: "").visible(["a", "b"]) == ["a", "b"])
        #expect(PageArrangement.text(["widgets/a, b.sh", "c"]) == "widgets/a, b.sh\nc")
    }
}
