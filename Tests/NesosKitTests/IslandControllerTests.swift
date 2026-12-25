import Foundation
import NesosKit
import SwiftUI
import Testing

@MainActor
struct IslandControllerTests {
    let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)

    private func activity(_ key: String, _ priority: ActivityPriority = .normal,
                          lifetime: ActivityLifetime = .persistent) -> IslandActivity {
        IslandActivity(key: key, priority: priority, lifetime: lifetime) { Text("L") } trailing: { Text("R") }
    }

    @Test func startsIdle() {
        #expect(controller.mode == .idle)
        #expect(controller.current == nil)
    }

    @Test func remembersOnlyAvailablePagesWhenEnabled() {
        controller.expand()
        controller.lastPage = "widgets/weather"
        controller.collapse()
        controller.expand()
        let pages: [FeatureID] = ["timer", "calendar", "widgets/weather"]
        #expect(!IslandSettings.rememberLastPage.defaultValue)
        #expect(controller.openingPage(in: pages, rememberLastPage: false) == "timer")
        #expect(controller.openingPage(in: pages, rememberLastPage: true) == "widgets/weather")
        #expect(controller.openingPage(in: pages, rememberLastPage: true, requested: "calendar") == "calendar")
        #expect(controller.openingPage(in: ["calendar"], rememberLastPage: true) == "calendar")
        #expect(controller.openingPage(in: [], rememberLastPage: true) == nil)
    }

    private func card(_ key: String, _ priority: ActivityPriority) -> IslandActivity {
        IslandActivity(key: key, priority: priority) { Text("L") } trailing: { Text("R") } expanded: { Text("Card") }
    }

    @Test func liveCardsTakePrecedenceUntilDismissed() {
        controller.lastPage = "calendar"
        let pages: [FeatureID] = ["player", "timer", "calendar"]
        controller.present(card("track", .low), from: "player")
        #expect(controller.openingPage(in: pages, rememberLastPage: true) == "player")
        controller.present(card("running", .normal), from: "timer")
        #expect(controller.openingPage(in: pages, rememberLastPage: true) == "timer")
        #expect(controller.openingPage(in: pages, rememberLastPage: true, requested: "calendar") == "calendar")
        #expect(controller.openingPage(in: pages, rememberLastPage: false) == "player")
        controller.dismissAll(from: "timer")
        #expect(controller.openingPage(in: pages, rememberLastPage: true) == "player")
        controller.dismissAll(from: "player")
        #expect(controller.lastPage == "calendar")
        #expect(controller.openingPage(in: pages, rememberLastPage: true) == "calendar")
    }

    @Test func onlyANewActivityRetargetsTheSamePage() {
        controller.present(card("first", .normal), from: "transfers")
        let first = controller.activityPage
        controller.present(card("first", .normal), from: "transfers")
        #expect(controller.activityPage == first)
        controller.present(card("second", .normal), from: "transfers")
        #expect(controller.activityPage != first)
        #expect(controller.priorityPage == "transfers")
    }

    @Test func ambientCardsNeedFocusAndCompactAlertsHaveNoPage() {
        controller.lastPage = "calendar"
        let pages: [FeatureID] = ["player", "calendar"]
        controller.present(card("track", .ambient), from: "player")
        #expect(controller.openingPage(in: pages, rememberLastPage: true) == "calendar")
        controller.present(activity("volume", .critical), from: "volume")
        #expect(controller.openingPage(in: pages, rememberLastPage: true) == "calendar")
        controller.expand(on: ActivityID(feature: "player", key: "track"))
        #expect(controller.openingPage(in: pages, rememberLastPage: true) == "player")
        controller.collapse()
        controller.dismissAll(from: "volume")
        controller.present(card("track", .critical), from: "player")
        #expect(controller.openingPage(in: pages, rememberLastPage: true) == "player")
    }

    @Test func pinnedWidgetOpensItsOwnPage() {
        controller.lastPage = "calendar"
        controller.present(activity("pin", .ambient).opening(page: "widgets/weather"), from: "widgets")
        #expect(controller.openingPage(in: ["widgets/weather", "calendar"], rememberLastPage: true) == "widgets/weather")
    }

    @Test func highestPriorityWins() {
        controller.present(activity("a", .high), from: "one")
        controller.present(activity("b", .low), from: "two")
        #expect(controller.current?.id == ActivityID(feature: "one", key: "a"))
        #expect(controller.mode == .compact)
    }

    @Test func tieGoesToMostRecent() {
        controller.present(activity("a"), from: "one")
        controller.present(activity("b"), from: "one")
        #expect(controller.current?.id.key == "b")
    }

    @Test func sameKeyReplacesInPlace() {
        controller.present(activity("a"), from: "one")
        controller.present(activity("b"), from: "one")
        controller.present(activity("a"), from: "one")
        #expect(controller.entries.count == 2)
        #expect(controller.current?.id.key == "b", "an update must not jump the queue")
    }

    @Test func dismissAllOnlyTouchesOneFeature() {
        controller.present(activity("a"), from: "one")
        controller.present(activity("b"), from: "one")
        controller.present(activity("c"), from: "two")
        controller.dismissAll(from: "one")
        #expect(controller.entries.keys.map(\.feature) == ["two"])
    }

    @Test func transientActivityExpires() async throws {
        controller.present(activity("a", lifetime: .transient(.milliseconds(20))), from: "one")
        #expect(controller.current != nil)
        try await waitUntil { controller.current == nil }
        #expect(controller.current == nil)
    }

    @Test func aCardStaysWhileItIsOpen() async throws {
        controller.present(activity("a", lifetime: .transient(.milliseconds(20))), from: "one")
        controller.expand()
        try await Task.sleep(for: .milliseconds(150))
        #expect(controller.current != nil, "its buttons must not go away under the pointer")
        controller.toggleExpanded()
        try await waitUntil { controller.current == nil }
        #expect(controller.current == nil)
    }

    @Test func aCardThatComesInAnOpenIslandStillGoes() async throws {
        controller.expand()
        controller.present(activity("a", lifetime: .transient(.milliseconds(20))), from: "one")
        try await waitUntil { controller.current == nil }
        #expect(controller.current == nil)
    }

    @Test func clickModeIgnoresHoverButClosesOnLeave() async throws {
        controller.expandsOnHover = false
        controller.setHovering(true)
        try await waitUntil { controller.mode == .idle }
        #expect(controller.mode == .idle)

        controller.toggleExpanded()
        #expect(controller.mode == .expanded)

        controller.setHovering(false)
        try await waitUntil { controller.mode == .idle }
        #expect(controller.mode == .idle)
    }

    @Test func fileDragOpensAndEndsWithoutHover() {
        controller.beginFileDrag()
        #expect(controller.isDraggingFiles)
        #expect(controller.mode == .expanded)
        controller.endFileDrag()
        #expect(!controller.isDraggingFiles)
        #expect(controller.mode == .idle)
    }

    @Test func untilCancelledReturnsOnCancel() async {
        let task = Task { await untilCancelled() }
        try? await Task.sleep(for: .milliseconds(20))
        task.cancel()
        await task.value
    }

    @Test func hoverExpandsAndCollapses() async throws {
        controller.setHovering(true)
        try await waitUntil { controller.mode == .expanded }
        #expect(controller.mode == .expanded)
        controller.setHovering(false)
        try await waitUntil { controller.mode == .idle }
        #expect(controller.mode == .idle)
    }
}

@MainActor
struct FeatureHostTests {
    final class Probe: IslandFeature {
        let descriptor = FeatureDescriptor(id: "probe", name: "Probe", systemImage: "circle", enabledByDefault: true)
        private(set) var wasCancelled = false

        func run(in context: IslandContext) async {
            context.present(IslandActivity(key: "hello") { Text("L") } trailing: { Text("R") })
            while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
            wasCancelled = true
        }
    }

    @Test func stopCancelsAndDismisses() async throws {
        let controller = IslandController()
        let probe = Probe()
        let host = FeatureHost(sink: controller, features: [probe])

        host.startEnabled()
        try await Task.sleep(for: .milliseconds(30))
        #expect(controller.current?.id == ActivityID(feature: "probe", key: "hello"))

        host.stop("probe")
        try await Task.sleep(for: .milliseconds(30))
        #expect(controller.current == nil)
        #expect(probe.wasCancelled)
        #expect(host.running.isEmpty)
    }
}

@MainActor
struct FeatureEnablementTests {
    final class Idle: IslandFeature {
        let descriptor: FeatureDescriptor
        init(_ id: FeatureID) { descriptor = FeatureDescriptor(id: id, name: "\(id.rawValue)", systemImage: "circle", enabledByDefault: true) }
        func run(in context: IslandContext) async {
            while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
        }
    }

    let defaults = MemoryDefaults()

    @Test func disabledFeaturesDoNotStart() {
        let first = FeatureHost(sink: IslandController(), features: [Idle("a"), Idle("b")], defaults: defaults)
        first.setEnabled("b", false)

        let relaunched = FeatureHost(sink: IslandController(), features: [Idle("a"), Idle("b")], defaults: defaults)
        relaunched.startEnabled()
        #expect(relaunched.running == ["a"])
        #expect(!relaunched.isEnabled("b"))
        relaunched.stopAll()
    }

    @Test func reenablingStartsTheFeature() {
        let host = FeatureHost(sink: IslandController(), features: [Idle("a")], defaults: defaults)
        host.setEnabled("a", false)
        #expect(host.running.isEmpty)
        host.setEnabled("a", true)
        #expect(host.running == ["a"])
        host.stopAll()
    }

    @Test func featureSettingsAreNamespaced() {
        let setting = Setting.feature("battery", "lowThreshold", default: 20)
        #expect(setting.key == "feature.battery.lowThreshold")
    }
}

@MainActor
struct IslandRankingTests {
    @Test func aCallSpeaksForItsMicrophone() {
        let controller = IslandController()
        controller.present(activity("privacy", .low), from: "privacy")
        controller.present(activity("music", .low), from: "music")
        controller.present(activity("call", .high).covering("privacy"), from: "calls")
        #expect(controller.ranked.map(\.id.feature) == ["calls", "music"])

        // Swiped away, the call says nothing any more.
        controller.swipeUp()
        #expect(controller.ranked.map(\.id.feature).contains("privacy"))
        controller.swipeDown()
        controller.dismissAll(from: "calls")
        #expect(controller.ranked.map(\.id.feature).contains("privacy"))
    }

    private func activity(_ key: String, _ priority: ActivityPriority, _ lifetime: ActivityLifetime = .persistent) -> IslandActivity {
        IslandActivity(key: key, priority: priority, lifetime: lifetime) { EmptyView() } trailing: { EmptyView() }
    }

    @Test func ambientStaysBehindEverythingAndOutOfTheBubble() {
        let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)
        controller.featureOrder = ["widgets", "music"]
        controller.present(activity("pin", .ambient), from: "widgets")
        #expect(controller.current?.id.key == "pin")
        controller.present(activity("song", .low), from: "music")
        #expect(controller.current?.id.key == "song")
        #expect(controller.secondary == nil)
    }

    @Test func anAnnouncementShowsItsLineThenSettles() {
        let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)
        let alert = IslandActivity(key: "a", priority: .critical, lifetime: .transient(.seconds(60))) { Text("L") } trailing: { Text("R") }
            .peek { Text("Line") }.announcing()
        controller.present(activity("song", .low), from: "music")
        controller.present(alert, from: "wifi")
        #expect(controller.mode == .peek)
        controller.isLocked = true
        #expect(controller.mode == .compact, "no text while the Mac is locked")
        controller.isLocked = false
        controller.dismiss(ActivityID(feature: "wifi", key: "a"))
        #expect(controller.mode == .compact)
        #expect(controller.announced == nil)
    }

    @Test func updatesDoNotAnnounceAgain() {
        let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)
        func export() -> IslandActivity { activity("export", .normal).peek { Text("Export") }.announcing() }
        controller.present(export(), from: "api")
        #expect(controller.announced != nil)
        controller.present(activity("other", .normal), from: "api")
        controller.dismiss(ActivityID(feature: "api", key: "export"))
        controller.present(activity("export", .normal), from: "api")
        controller.present(export(), from: "api")
        #expect(controller.announced == nil)
    }

    @Test func privateActivitiesHideWhileLocked() {
        let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)
        controller.present(activity("message", .critical).hiddenOnLockScreen(), from: "messages")
        controller.present(activity("song", .low), from: "music")
        #expect(controller.current?.id.key == "message")
        controller.isLocked = true
        #expect(controller.current?.id.key == "song")
    }

    @Test func staysOpenWhileSomeoneTypes() async throws {
        let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)
        controller.setHovering(true)
        try await waitUntil { controller.isExpanded }
        controller.isTyping = true
        controller.setHovering(false)
        try await Task.sleep(for: .milliseconds(80))
        #expect(controller.isExpanded)
        controller.isTyping = false
        try await waitUntil { !controller.isExpanded }
        #expect(!controller.isExpanded)
    }

    @Test func swipeUpHidesAndSwipeDownRestores() {
        let controller = IslandController()
        controller.present(activity("song", .normal), from: "music")
        controller.swipeUp()
        #expect(controller.current == nil)
        #expect(controller.entries.count == 1)
        controller.swipeDown()
        #expect(controller.current?.id.key == "song")
        #expect(!controller.isExpanded)
        controller.swipeDown()
        #expect(controller.isExpanded)
        controller.swipeUp()
        #expect(!controller.isExpanded)
    }

    @Test func aNewAlertShowsEvenIfItsKeyWasHidden() {
        let controller = IslandController()
        controller.present(activity("level", .critical, .transient(.seconds(5))), from: "volume")
        controller.swipeUp()
        #expect(controller.current == nil)
        controller.present(activity("level", .critical, .transient(.seconds(5))), from: "volume")
        #expect(controller.current?.id.feature == "volume")
    }

    @Test func userOrderBeatsPriorityButNotAlerts() {
        let controller = IslandController()
        controller.present(activity("song", .normal), from: "music")
        controller.present(activity("timer", .high), from: "timer")
        #expect(controller.current?.id.feature == "timer")

        controller.featureOrder = ["music", "timer"]
        #expect(controller.current?.id.feature == "music")
        #expect(controller.secondary?.id.feature == "timer")

        controller.present(activity("level", .critical, .transient(.seconds(5))), from: "volume")
        #expect(controller.current?.id.feature == "volume")
    }
}

@MainActor
struct IslandLockTests {
    @Test func blockingKeepsTheIslandClosed() {
        let controller = IslandController()
        controller.expand()
        #expect(controller.isExpanded)
        controller.blocksExpansion = true
        #expect(!controller.isExpanded)
        controller.expand()
        controller.toggleExpanded()
        controller.swipeDown()
        #expect(!controller.isExpanded)
        controller.blocksExpansion = false
        controller.expand()
        #expect(controller.isExpanded)
    }
}

@MainActor
struct FeatureDefaultsTests {
    final class Plain: IslandFeature {
        let descriptor: FeatureDescriptor
        init(_ id: FeatureID, essential: Bool) {
            descriptor = FeatureDescriptor(id: id, name: "\(id.rawValue)", systemImage: "circle", enabledByDefault: essential)
        }
        func run(in context: IslandContext) async {}
    }

    @Test func onlyEssentialsStartOnAndChoicesPersist() throws {
        let defaults = MemoryDefaults()
        let features = [Plain("core", essential: true), Plain("extra", essential: false)]
        let host = FeatureHost(sink: IslandController(), features: features, defaults: defaults)
        #expect(host.isEnabled("core"))
        #expect(!host.isEnabled("extra"))
        host.setEnabled("extra", true)
        host.setEnabled("core", false)
        let relaunched = FeatureHost(sink: IslandController(), features: features, defaults: defaults)
        #expect(relaunched.isEnabled("extra"))
        #expect(!relaunched.isEnabled("core"))
    }
}

@MainActor
struct IslandFocusTests {
    @Test func opensOnTheWaitingActivityUntilItCloses() {
        let controller = IslandController()
        let activity = { (key: String, priority: ActivityPriority) in
            IslandActivity(key: key, priority: priority) { EmptyView() } trailing: { EmptyView() }
        }
        controller.present(activity("alert", .critical), from: "a")
        controller.present(activity("timer", .low), from: "b")
        let waiting = ActivityID(feature: "b", key: "timer")
        controller.expand(on: waiting)
        #expect(controller.isExpanded)
        #expect(controller.current?.id == waiting)
        controller.collapseIfIdle()
        #expect(!controller.isExpanded)
        #expect(controller.current?.id == ActivityID(feature: "a", key: "alert"))
    }

    @Test func staysOpenUnderThePointer() async throws {
        let controller = IslandController(hoverInDelay: .zero)
        controller.setHovering(true)
        try await waitUntil { controller.isExpanded }
        controller.collapseIfIdle()
        #expect(controller.isExpanded)
    }
}

/// Other tests may hold the main actor for a moment, so a fixed pause is not enough.
@MainActor
func waitUntil(_ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(2)
    while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(5)) }
}
