import AppKit
import Foundation
@testable import NesosKit
@testable import NesosUI
import SwiftUI
import Testing

@MainActor
struct PeekTests {
    private func controller(opens: Bool = true, peekTime: Duration = .milliseconds(150)) -> IslandController {
        let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)
        controller.expandsOnHover = opens
        controller.peekTime = peekTime
        return controller
    }

    private let activity = IslandActivity(key: "a") { Text("L") } trailing: { Text("R") }

    @Test func peeksThenOpens() async throws {
        let controller = controller()
        controller.setHovering(true)
        try await waitUntil { controller.mode == .peek }
        #expect(controller.mode == .peek)
        try await waitUntil { controller.mode == .expanded }
        #expect(controller.mode == .expanded)
        #expect(!controller.isPeeking)
    }

    @Test func leavingEarlyNeverOpens() async throws {
        let controller = controller(peekTime: .seconds(60))
        controller.present(activity, from: "one")
        controller.setHovering(true)
        try await waitUntil { controller.mode == .peek }
        controller.setHovering(false)
        try await waitUntil { controller.mode == .compact }
        #expect(controller.mode == .compact)
    }

    @Test func clickModeOnlyPeeks() async throws {
        let controller = controller(opens: false, peekTime: .zero)
        controller.setHovering(true)
        try await waitUntil { controller.mode == .peek }
        try await Task.sleep(for: .milliseconds(80))
        #expect(controller.mode == .peek)
        controller.toggleExpanded()
        #expect(controller.mode == .expanded)
    }

    @Test func pullingStopsTheOpeningAndHides() async throws {
        let controller = controller(peekTime: .zero)
        controller.present(activity, from: "one")
        controller.setHovering(true)
        controller.beginPull()
        try await Task.sleep(for: .milliseconds(80))
        #expect(controller.mode == .compact, "the island must not open under the fingers")
        controller.endPull(.up)
        #expect(controller.mode == .idle)
        controller.endPull(.down)
        #expect(controller.mode == .compact)
    }

    @Test func anEffectPlaysOnceForEachArrival() {
        let controller = controller()
        controller.present(activity, from: "one")
        #expect(controller.current?.effectRun == 0)
        controller.present(activity.arriving(with: .shake), from: "one")
        let first = controller.current?.effectRun
        #expect(first != 0)
        controller.present(activity.arriving(with: .shake), from: "one")
        #expect(controller.current?.effectRun == first, "an update is not an arrival")
    }
}

struct SwipeTests {
    private func swipe(_ steps: [(x: CGFloat, y: CGFloat)], every interval: Double) -> (IslandSwipe, Double) {
        var swipe = IslandSwipe()
        var time = 0.0
        for step in steps {
            time += interval
            swipe.add(x: step.x, y: step.y, at: time)
        }
        return (swipe, time)
    }

    @Test func aLongPullCounts() {
        let (swipe, end) = swipe(Array(repeating: (0, -5), count: 10), every: 0.05)
        #expect(swipe.outcome(at: end + 1) == .up)
    }

    @Test func aShortFlickCounts() {
        let (swipe, end) = swipe(Array(repeating: (0, 6), count: 4), every: 0.008)
        #expect(swipe.outcome(at: end) == .down)
        #expect(swipe.outcome(at: end + 0.5) == nil, "the fingers stopped before lifting")
    }

    @Test func aSmallOrSidewaysMoveDoesNothing() {
        let (small, end) = swipe(Array(repeating: (0, 3), count: 4), every: 0.05)
        #expect(small.outcome(at: end) == nil)
        let (side, sideEnd) = swipe(Array(repeating: (20, 6), count: 10), every: 0.01)
        #expect(side.outcome(at: sideEnd) == nil)
    }

    @Test func resistanceNeverPassesItsLimit() {
        let values = [0, 10, 40, 200, 5000].map { IslandSwipe.resistance($0, limit: 44) }
        #expect(values == values.sorted() && values[0] == 0 && values.allSatisfy { $0 < 44 })
        #expect(IslandSwipe.resistance(-40, limit: 44) == IslandSwipe.resistance(40, limit: 44))
    }

    @MainActor @Test func theIslandGivesWayInTheRightDirection() {
        let geometry = NotchGeometry(notchSize: CGSize(width: 190, height: 32), hasNotch: true, isFloating: false)
        let size = IslandLayout.size(for: .compact, in: geometry)
        func stretch(_ distance: CGFloat) -> IslandStretch {
            IslandStretch(distance: distance, mode: .compact, size: size, geometry: geometry)
        }
        #expect(stretch(0).size == size)
        #expect(stretch(-500).size.width >= geometry.notchSize.width, "never narrower than the notch")
        #expect(stretch(-20).size.width < size.width && stretch(-20).size.height == size.height)
        #expect(stretch(20).size.height > size.height)
    }
}

struct HomeBoardTests {
    private let all: Set = ["a", "b", "c", "d", "e"]

    @Test func readsAndWritesNamesWithSpaces() {
        let board = HomeBoard("wide a\nsmall widgets/my page.sh\nhuge b\nsmall a\nfull c\nnonsense")
        #expect(board.items == [.init(id: "a", size: .wide), .init(id: "widgets/my page.sh", size: .small), .init(id: "c", size: .full)])
        #expect(HomeBoard(board.text) == board)
    }

    @Test func fillsTheFirstFreePlace() {
        let places = HomeBoard("small a\nwide b\nwide c\nsmall d").places(available: all)
        #expect(places.map { [$0.column, $0.row] } == [[0, 0], [1, 0], [0, 1], [3, 0]])
    }

    @Test func whatIsOffLeavesItsPlaceAndComesBack() {
        let board = HomeBoard("wide a\nwide b\nwide c\nwide d\nwide e")
        #expect(board.places(available: all).map(\.id) == ["a", "b", "c", "d"])
        #expect(board.places(available: ["a", "b", "c", "e"]).map(\.id) == ["a", "b", "c", "e"])
        let edited = board.removing("a", available: ["a", "b", "c", "e"])
        #expect(edited.items.map(\.id) == ["b", "c", "d", "e"], "d is off, not removed")
    }

    @Test func aFreedPlaceStaysFree() {
        let board = HomeBoard("wide a\nwide b\nwide c\nwide d\nwide e").removing("a", available: all)
        #expect(board.places(available: all).map(\.id) == ["b", "c", "d"])
    }

    @Test func refusesWhatDoesNotFit() throws {
        let full = HomeBoard("wide a\nwide b\nwide c\nwide d")
        #expect(full.resizing("a", available: all)?.items.first?.size == .small, "the whole width does not fit")
        #expect(HomeBoard("small a\nwide b\nsmall e\nwide c\nwide d").resizing("a", available: all) == nil)
        #expect(HomeBoard("wide a").resizing("a", available: all)?.items == [.init(id: "a", size: .full)])
        #expect(HomeBoard("full a\nfull b\nwide c").places(available: all).map(\.id) == ["a", "b"])
    }

    @Test func aNewBlockFillsTheRowBeforeStartingAnother() {
        func added(to text: String) -> HomeBoard.Item? { HomeBoard(text).adding("e", available: all)?.items.last }
        #expect(added(to: "")?.size == .full)
        #expect(added(to: "wide a")?.size == .wide)
        #expect(added(to: "wide a\nsmall b")?.size == .small)
        #expect(added(to: "full a")?.size == .full)
    }

    @Test func emptyRowsAreNotCounted() {
        #expect(HomeBoard("").rowCount(available: all) == 0)
        #expect(HomeBoard("wide a\nwide b").rowCount(available: all) == 1)
        #expect(HomeBoard("full a\nsmall b").rowCount(available: all) == 2)
        #expect(HomeBoard("full a\nsmall b").rowCount(available: ["b"]) == 1, "a block that is off leaves no hole")
        #expect(HomeBoardView.fittingHeight(rows: 2, in: 176) == 176)
        #expect(HomeBoardView.fittingHeight(rows: 1, in: 176) == 98)
        #expect(HomeBoardView.fittingHeight(rows: 0, in: 176) == 98)
    }

    @Test func wideBlocksShrinkToMakeRoom() throws {
        let board = try #require(HomeBoard("wide a\nwide b\nwide c\nwide d").adding("e", available: all))
        #expect(board.places(available: all).map(\.id) == ["a", "b", "c", "d", "e"])
        #expect(board.items.first { $0.id == "a" }?.size == .wide, "the last ones shrink first")
        let full = HomeBoard((1...8).map { "small \($0)" }.joined(separator: "\n"))
        #expect(full.adding("9", available: Set((1...9).map(String.init))) == nil)
    }

    @Test func movesTakeTheTargetsPlace() {
        let board = HomeBoard("small a\nsmall b\nsmall c")
        #expect(board.moving("a", to: "c", available: all)?.items.map(\.id) == ["b", "c", "a"])
        #expect(board.moving("c", to: "a", available: all)?.items.map(\.id) == ["c", "a", "b"])
        #expect(board.moving("a", to: "a", available: all) == nil)
    }

    @MainActor @Test func theHomePageComesFirstUntilMoved() {
        #expect(PageArrangement(order: "x", hidden: "", shown: "").sorted(["home", "x"]) == ["home", "x"])
        #expect(PageArrangement(order: "x\nhome", hidden: "", shown: "").sorted(["home", "x"]) == ["x", "home"])
    }

    @Test func theHomePageIsOffUntilTurnedOn() {
        var pages = PageArrangement(order: "", hidden: "home", shown: "")
        #expect(pages.visible(["home", "x"]) == ["x"])
        pages.setVisible("home", true)
        pages.setVisible("x", false)
        #expect(pages.visible(["home", "x"]) == ["home"])
        #expect(pages.hidden == ["x"] && pages.shown == ["home"])
    }
}

struct CountdownTests {
    @Test func countsWholeSecondsAndStopsAtZero() {
        let now = Date(timeIntervalSince1970: 1000)
        #expect(CountdownText.secondsLeft(until: now.addingTimeInterval(300), at: now) == 300)
        #expect(CountdownText.secondsLeft(until: now.addingTimeInterval(-5), at: now) == 0)
        #expect(CountdownText.format(0) == "0:00")
        #expect(CountdownText.format(297) == "4:57")
        #expect(CountdownText.format(3661) == "1:01:01")
    }
}

@MainActor
struct SettingsRequestTests {
    @Test func aPageOpensItsOwnSettings() {
        let host = FeatureHost(sink: IslandController(), features: [], defaults: UserDefaults(suiteName: "nesos.tests.\(UUID().uuidString)")!)
        var opened = 0
        host.showSettings = { opened += 1 }
        host.openSettings(of: "widgets", item: "weather.sh")
        #expect(opened == 1)
        #expect(host.settingsRequest == FeatureHost.SettingsRequest(feature: "widgets", item: "weather.sh"))
        #expect(host.availableTiles.isEmpty)
    }
}

@MainActor
struct SwipeWindowTests {
    private func scroll(_ phase: Int64, y: Int32) throws -> NSEvent {
        let event = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: y, wheel2: 0, wheel3: 0))
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        return try #require(NSEvent(cgEvent: event))
    }

    /// Whether a long swipe opens the island. The fingers can leave its window on the way.
    private func opens(startsOnIsland: Bool, endsOnIsland: Bool) throws -> Bool {
        let controller = IslandController()
        let host = FeatureHost(sink: controller, features: [], defaults: UserDefaults(suiteName: "nesos.tests.\(UUID().uuidString)")!)
        let window = IslandWindowController(controller: controller, host: host)
        // The way down depends on natural scrolling, which the Mac running the tests may not use.
        let down: Int32 = try scroll(1, y: 1).isDirectionInvertedFromDevice ? 40 : -40
        window.handleSwipe(try scroll(1, y: down), onIsland: startsOnIsland)
        for _ in 0..<10 { window.handleSwipe(try scroll(2, y: down), onIsland: endsOnIsland) }
        window.handleSwipe(try scroll(4, y: 0), onIsland: endsOnIsland)
        return controller.isExpanded
    }

    @Test func onlySwipesThatStartOnTheIslandMoveIt() throws {
        #expect(try opens(startsOnIsland: true, endsOnIsland: true))
        #expect(try opens(startsOnIsland: true, endsOnIsland: false))
        #expect(try !opens(startsOnIsland: false, endsOnIsland: false), "scrolling in Settings")
        #expect(try !opens(startsOnIsland: false, endsOnIsland: true))
    }
}
