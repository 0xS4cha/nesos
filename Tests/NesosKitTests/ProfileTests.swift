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
        defaults = MemoryDefaults()
        host = FeatureHost(sink: IslandController(), features: [Plain("messages", on: true), Plain("timer", on: true), Plain("stats", on: false)], defaults: defaults)
        host.startEnabled()
    }

    /// A Wednesday.
    private let noon = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!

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
        store.follow(ProfileConditions(focus: "focus.work", date: noon))
        #expect(store.activeID == work.id)
        store.follow(ProfileConditions(date: noon))
        #expect(store.activeID == other.id)
    }

    @Test func aFocusThatEndsWhileNesosIsClosedIsNoticed() {
        let first = store()
        let work = first.add(.work)
        first.update(work.id) { $0.focus = "focus.work" }
        first.follow(ProfileConditions(focus: "focus.work", date: noon))
        #expect(first.activeID == work.id)
        let second = store()
        second.follow(ProfileConditions(date: noon))
        #expect(second.activeID == "main")
    }

    @Test func aChoiceMadeByHandWins() {
        let store = store()
        let work = store.add(.work), other = store.add(.personal)
        store.update(work.id) { $0.focus = "focus.work" }
        store.follow(ProfileConditions(focus: "focus.work", date: noon))
        store.activate(other.id)
        store.follow(ProfileConditions(focus: "focus.work", date: noon))
        #expect(store.activeID == other.id, "The same Focus, read again")
        store.follow(ProfileConditions(date: noon))
        #expect(store.activeID == other.id)
    }

    @Test func theWayBackSurvivesARestart() {
        let first = store()
        let work = first.add(.work)
        first.update(work.id) { $0.focus = "focus.work" }
        first.follow(ProfileConditions(focus: "focus.work", date: noon))
        let second = store()
        #expect(second.activeID == work.id)
        second.follow(ProfileConditions(focus: "focus.work", date: noon))
        second.follow(ProfileConditions(date: noon))
        #expect(second.activeID == "main")
    }

    @Test func theHoursBringTheirProfileThenLeave() {
        let store = store()
        let work = store.add(.work)
        store.update(work.id) { $0.schedule = .office }
        store.follow(ProfileConditions(date: noon.addingTimeInterval(-4 * 3600)))
        #expect(store.activeID == "main")
        store.follow(ProfileConditions(date: noon))
        #expect(store.activeID == work.id)
        store.follow(ProfileConditions(date: noon.addingTimeInterval(6 * 3600)))
        #expect(store.activeID == "main")
    }

    @Test func theDisplayGoesBeforeTheFocusAndTheHours() {
        let store = store()
        let work = store.add(.work), stage = store.add(.presentation), calm = store.add(.personal)
        store.update(work.id) { $0.schedule = .office }
        store.update(stage.id) { $0.usesDisplay = true }
        store.update(calm.id) { $0.focus = "calm" }
        store.follow(ProfileConditions(date: noon))
        store.follow(ProfileConditions(focus: "calm", date: noon))
        #expect(store.activeID == calm.id)
        store.follow(ProfileConditions(focus: "calm", hasExternalDisplay: true, date: noon))
        #expect(store.activeID == stage.id)
        store.follow(ProfileConditions(date: noon))
        #expect(store.activeID == work.id, "the hours are not over")
        store.follow(ProfileConditions(date: noon.addingTimeInterval(8 * 3600)))
        #expect(store.activeID == "main", "back to the first one")
    }

    @Test func aChoiceMadeByHandSurvivesARestart() {
        let first = store()
        let work = first.add(.work)
        first.update(work.id) { $0.schedule = .office }
        first.follow(ProfileConditions(date: noon))
        first.activate("main")
        let second = store()
        second.follow(ProfileConditions(date: noon.addingTimeInterval(60)))
        #expect(second.activeID == "main")
    }

    @Test func aSharedProfileDoesNotTurnOnByItself() throws {
        let store = store()
        let work = store.add(.work)
        store.update(work.id) {
            $0.schedule = .office
            $0.usesDisplay = true
        }
        let file = try SettingsBackup(reading: SettingsBackup(sharing: store.profiles[1]).data())
        #expect(file.profiles[0].schedule == nil && file.profiles[0].usesDisplay == nil)
        #expect(try JSONDecoder().decode([Profile].self, from: JSONEncoder().encode(store.profiles)) == store.profiles)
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

struct ProfileScheduleTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }

    /// The 14th is a Monday.
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func officeHours() {
        let office = ProfileSchedule.office
        #expect(office.contains(date(14, 9), calendar: calendar) && office.contains(date(18, 17, 59), calendar: calendar))
        #expect(!office.contains(date(14, 8, 59), calendar: calendar) && !office.contains(date(14, 18), calendar: calendar))
        #expect(!office.contains(date(19, 12), calendar: calendar), "a Saturday")
    }

    @Test func aNightBelongsToTheDayItBegins() {
        let night = ProfileSchedule(days: [7], start: 22 * 60, end: 7 * 60)
        #expect(night.contains(date(19, 23), calendar: calendar) && night.contains(date(20, 6), calendar: calendar))
        #expect(!night.contains(date(19, 6), calendar: calendar) && !night.contains(date(20, 23), calendar: calendar))
    }

    @Test func aStrangeFileIsCleaned() {
        #expect(ProfileSchedule(days: [0, 3, 9], start: 0, end: 60).cleaned?.days == [3])
        #expect(ProfileSchedule(days: [9], start: 0, end: 60).cleaned == nil && ProfileSchedule(days: [1], start: -5, end: 60).cleaned == nil)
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
