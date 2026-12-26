import CoreGraphics
import Foundation
@testable import NesosKit
import SwiftUI
import Testing

@MainActor
struct CompanionTests {
    /// Time passes only when asked to.
    @MainActor
    final class Clock {
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        private var sleepers: [(end: Date, wake: CheckedContinuation<Void, Never>)] = []

        func sleep(_ seconds: TimeInterval) async {
            await withCheckedContinuation { sleepers.append((now.addingTimeInterval(seconds), $0)) }
        }

        func pass(_ seconds: TimeInterval) async {
            await settle()
            let target = now.addingTimeInterval(seconds)
            while let next = sleepers.map(\.end).min(), next <= target {
                now = next
                let due = sleepers.filter { $0.end <= next }
                sleepers.removeAll { $0.end <= next }
                due.forEach { $0.wake.resume() }
                await settle()
            }
            now = target
        }

        func settle() async { for _ in 0..<30 { await Task.yield() } }
        func finish() { sleepers.forEach { $0.wake.resume() }; sleepers = [] }
    }

    private let clock = Clock()
    private let companion: Companion
    private let song = ActivityID(feature: "nowplaying", key: "player")
    private let question = ActivityID(feature: "claude", key: "question")

    init() {
        companion = Companion(now: { [clock] in clock.now }, sleep: { [clock] in await clock.sleep($0) })
    }

    private func wake() { companion.wake { false } }

    @Test func staysInUntilWoken() async {
        companion.feel(.cheering, about: song)
        #expect(!companion.isOut)
        wake()
        #expect(companion.isOut)
        companion.rest()
        #expect(!companion.isOut && !companion.react(.hello))
        clock.finish()
    }

    @Test func comesOutThenGoesBackIn() async {
        wake()
        companion.feel(.listening, about: song)
        #expect(companion.isOut && companion.mood == .listening)
        await clock.pass(9)
        #expect(companion.isOut)
        await clock.pass(2)
        #expect(!companion.isOut)
        companion.feel(.listening, about: song)
        #expect(!companion.isOut, "not at every song")
        await clock.pass(200)
        companion.feel(.listening, about: song)
        #expect(companion.isOut)
        clock.finish()
    }

    @Test func aWaitingQuestionComesBackAfterOtherNews() async {
        wake()
        companion.feel(.asking, about: question)
        #expect(!companion.react(.cheering), "a question goes first")
        companion.smellFile()
        #expect(companion.mood == .eating)
        companion.fileLeft(eaten: true)
        #expect(companion.mood == .gulping)
        await clock.pass(2)
        #expect(companion.isOut && companion.mood == .asking)
        companion.forget(question)
        #expect(!companion.isOut)
        clock.finish()
    }

    @Test func aForgottenQuestionDoesNotHangForEver() async {
        wake()
        companion.feel(.asking, about: question)
        await clock.pass(60)
        #expect(!companion.isOut)
        clock.finish()
    }

    @Test func returnsForTheLastSeconds() async {
        wake()
        companion.feel(.watching(until: clock.now.addingTimeInterval(60)), about: song)
        await clock.pass(10)
        #expect(!companion.isOut)
        await clock.pass(41)
        #expect(companion.isOut)
        companion.forget(song)
        #expect(!companion.isOut)
        clock.finish()
    }

    @Test func aStoppedTimerCallsNobody() async {
        wake()
        companion.feel(.watching(until: clock.now.addingTimeInterval(60)), about: song)
        await clock.pass(10)
        companion.forget(song)
        await clock.pass(60)
        #expect(!companion.isOut)
        clock.finish()
    }

    @Test func hidesFromOthers() async {
        var isShared = false
        companion.wake { isShared }
        companion.react(.hello)
        isShared = true
        companion.check()
        #expect(!companion.isOut)
        #expect(!companion.react(.cheering))
        clock.finish()
    }

    @Test func nodsOffOnceANight() async throws {
        let calendar = Calendar.current
        let evening = try #require(calendar.date(bySettingHour: 23, minute: 10, second: 0, of: clock.now))
        clock.now = evening.addingTimeInterval(-7200)
        wake()
        companion.check()
        #expect(!companion.isOut)
        clock.now = evening
        companion.check()
        #expect(companion.isOut && companion.mood == .sleeping)
        await clock.pass(3600)
        companion.check()
        #expect(!companion.isOut)
        clock.finish()
    }

    @Test func looksOutForThePointerAndLikesStrokes() async {
        wake()
        companion.origin = CGPoint(x: 500, y: 1000)
        let under = CGPoint(x: 480, y: 945)
        companion.pointerMoved(to: under, bottom: 968, isOpen: false)
        await clock.pass(0.3)
        companion.pointerMoved(to: CGPoint(x: 480, y: 500), bottom: 968, isOpen: false)
        await clock.pass(2)
        #expect(!companion.isOut, "only passing by")
        companion.pointerMoved(to: under, bottom: 968, isOpen: false)
        await clock.pass(1)
        #expect(companion.isOut && companion.mood == .curious)
        for step in 0..<6 {
            companion.pointerMoved(to: CGPoint(x: step.isMultiple(of: 2) ? 485 : 515, y: 945), bottom: 968, isOpen: false)
        }
        #expect(companion.isPetted)
        await clock.pass(1)
        #expect(companion.isPetted)
        await clock.pass(8)
        #expect(!companion.isPetted && !companion.isOut)
        clock.finish()
    }

    @Test func keepsItsHeadsetForTheWholeCall() async {
        let call = ActivityID(feature: "calls", key: "call")
        wake()
        companion.feel(.calling, about: call)
        #expect(companion.isOut && companion.mood == .calling && companion.isOnCall)
        await clock.pass(10)
        #expect(!companion.isOut)
        companion.react(.cheering)
        #expect(companion.isOnCall && companion.mood == .cheering)
        companion.forget(call)
        #expect(!companion.isOnCall)
        clock.finish()
    }

    @Test func aHotMacIsNotSaidAgainAndAgain() async {
        wake()
        #expect(companion.react(.hot))
        await clock.pass(60)
        #expect(!companion.react(.hot))
        await clock.pass(1800)
        #expect(companion.react(.hot))
        clock.finish()
    }

    @Test func pluggingInFeedsIt() async {
        let low = ActivityID(feature: "battery", key: "low"), power = ActivityID(feature: "battery", key: "power")
        wake()
        companion.feel(.hungry, about: low)
        #expect(companion.mood == .hungry)
        companion.feel(.gulping, about: power)
        companion.forget(low)
        #expect(companion.isOut && companion.mood == .gulping)
        await clock.pass(2)
        #expect(!companion.isOut)
        clock.finish()
    }

    @Test func neverTheSameGestureTwiceInARow() async throws {
        wake()
        var last: CompanionGesture?
        for _ in 0..<12 {
            #expect(companion.react(.curious))
            let gesture = try #require(companion.gesture)
            #expect(gesture != last)
            last = gesture
            await clock.pass(700)
        }
        companion.react(.asking)
        #expect(companion.gesture == nil, "a question is serious")
        clock.finish()
    }

    @Test func gesturesEndBeforeItGoesBackIn() {
        for mood in [CompanionMood.curious, .hello, .typing, .watching(until: .now)] {
            let (gestures, start) = CompanionGesture.choices(for: mood)
            #expect(!gestures.isEmpty && gestures.allSatisfy { start + $0.length <= (mood.duration ?? 0) + 0.45 }, "\(mood)")
        }
    }

    @Test func theEyesFollowThePointerWithoutJumping() throws {
        var gaze = CompanionGaze()
        let middle = CGPoint(x: 500, y: 900)
        gaze.follow(CGPoint(x: 300, y: 900), from: middle, at: 10)
        #expect(try #require(gaze.eyes).x < -0.7 && !gaze.isFollowing)
        gaze.follow(CGPoint(x: 340, y: 900), from: middle, at: 10.033)
        gaze.follow(CGPoint(x: 700, y: 700), from: middle, at: 10.4)
        let first = try #require(gaze.eyes)
        #expect(gaze.isFollowing && first.x < 0.7)
        for step in 1...30 { gaze.follow(CGPoint(x: 700, y: 700), from: middle, at: 10.4 + Double(step) / 30) }
        let last = try #require(gaze.eyes)
        #expect(last.x > 0.6 && last.y > 0.6 && hypot(last.x, last.y) <= 1, "down is positive")
        #expect(gaze.attention > 0.9)
        for step in 1...90 { gaze.follow(CGPoint(x: 700, y: 700), from: middle, at: 11.4 + Double(step) / 30) }
        #expect(!gaze.isFollowing && gaze.attention < 0.1, "a pointer at rest is forgotten")
    }

    @Test func aPointerTooFastMakesItBlinkOnce() {
        var gaze = CompanionGaze()
        gaze.follow(CGPoint(x: 0, y: 0), from: .zero, at: 5)
        gaze.follow(CGPoint(x: 20, y: 0), from: .zero, at: 5.03)
        #expect(!gaze.isBlinking)
        gaze.follow(CGPoint(x: 220, y: 0), from: .zero, at: 5.06)
        #expect(gaze.isBlinking)
        gaze.follow(CGPoint(x: 420, y: 0), from: .zero, at: 5.26)
        gaze.follow(CGPoint(x: 720, y: 0), from: .zero, at: 5.29)
        #expect(!gaze.isBlinking, "it does not flutter")
    }

    @Test func smallMomentsStayInTheIsland() {
        let now = Date(timeIntervalSince1970: 0)
        #expect(CompanionMood.typing.isPeek(at: now) && CompanionMood.typing.kick == 0)
        #expect(!CompanionMood.cheering.isPeek(at: now) && CompanionMood.cheering.kick > 0)
        #expect(CompanionMood.watching(until: now.addingTimeInterval(60)).isPeek(at: now))
        #expect(!CompanionMood.watching(until: now.addingTimeInterval(9)).isPeek(at: now))
    }

    @Test func sitsUnlessItIsOutOrHidden() {
        var isBlocked = false
        let companion = Companion(sleep: { _ in try await Task.sleep(for: .seconds(60)) })
        #expect(!companion.canSit)
        companion.wake { isBlocked }
        #expect(companion.canSit)
        isBlocked = true
        #expect(!companion.canSit)
        isBlocked = false
        companion.feel(.asking, about: ActivityID(feature: "a", key: "b"))
        #expect(!companion.canSit, "it is already under the island")
    }

    @Test func eachNameHasItsShape() {
        #expect(CompanionShape(name: "Ploc") == CompanionShape(name: "Ploc"))
        #expect(CompanionShape(name: "Ploc") != CompanionShape(name: "Plop"))
        for name in ["", "Ploc", "Zoé", "🫧"] {
            let bounds = CompanionShape(name: name).path(radius: 10, sway: 0).boundingBoxOfPath
            #expect(bounds.width > 17 && bounds.width < 26 && bounds.height > 17 && bounds.height < 23)
        }
    }

    @Test func activitiesTellTheirMood() async {
        let controller = IslandController()
        controller.companion.wake { false }
        func build(_ mood: CompanionMood?) -> IslandActivity {
            IslandActivity(key: "build", lifetime: .persistent) { Color.clear } trailing: { Color.clear }.mood(mood)
        }
        controller.present(build(nil), from: "github")
        #expect(!controller.companion.isOut)
        controller.present(build(.hiding), from: "github")
        #expect(controller.companion.mood == .hiding && controller.companion.isOut)
        controller.beginFileDrag()
        #expect(controller.companion.mood == .eating)
        controller.endFileDrag(dropped: true)
        #expect(controller.companion.mood == .gulping)
        controller.companion.rest()
    }
}
