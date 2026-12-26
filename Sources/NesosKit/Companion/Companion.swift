import CoreGraphics
import Foundation
import Observation
import SwiftUI

/// Decides when the companion comes out of the island, and what for. It follows the moods of the
/// activities, and stays in the island the rest of the time.
@MainActor
@Observable
public final class Companion {
    public private(set) var mood: CompanionMood = .curious
    public private(set) var isOut = false
    public private(set) var isPetted = false
    /// When the mood began.
    public private(set) var since = Date.distantPast
    /// What it does of its own accord this time.
    public private(set) var gesture: CompanionGesture?
    /// It keeps its headset during a call, whatever else happens.
    public private(set) var isOnCall = false

    /// The colour of the activity it reacts to.
    public private(set) var tint: Color?
    /// Changes each time the island takes a blow from it, `kick` strong.
    public private(set) var kicks = 0
    @ObservationIgnored public private(set) var kick = 0.0

    /// The middle of the top of the island, on the screen.
    @ObservationIgnored public var origin: CGPoint?

    public private(set) var isAwake = false
    @ObservationIgnored private var isBlocked: () -> Bool = { false }
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let sleep: (TimeInterval) async throws -> Void

    @ObservationIgnored private var moods: [ActivityID: CompanionMood] = [:]
    @ObservationIgnored private var tints: [ActivityID: Color] = [:]
    @ObservationIgnored private var source: ActivityID?
    @ObservationIgnored private var outings: [String: Date] = [:]
    @ObservationIgnored private var gestures: [String: CompanionGesture] = [:]
    @ObservationIgnored private var countdowns: [ActivityID: Task<Void, Never>] = [:]
    @ObservationIgnored private var ending: Task<Void, Never>?
    @ObservationIgnored private var dwelling: Task<Void, Never>?
    @ObservationIgnored private var calming: Task<Void, Never>?
    @ObservationIgnored private var lastPointer: CGPoint?
    @ObservationIgnored private var stroke: CGFloat = 0
    @ObservationIgnored private var lastNight: Date?

    nonisolated static let lastSeconds: TimeInterval = 10

    public init(
        now: @escaping () -> Date = { .now },
        sleep: @escaping (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
    ) {
        self.now = now
        self.sleep = sleep
    }

    /// `isBlocked` tells when it must not be seen: locked screen, screen being shared.
    public func wake(isBlocked: @escaping () -> Bool) {
        self.isBlocked = isBlocked
        isAwake = true
        for (id, mood) in moods { feel(mood, about: id, tint: tints[id]) }
    }

    public func rest() {
        isAwake = false
        for task in countdowns.values { task.cancel() }
        countdowns = [:]
        dwelling?.cancel()
        dwelling = nil
        goIn()
    }

    /// Called now and then: goes in when it must not be seen, and nods off once a night.
    public func check() {
        guard isAwake else { return }
        if isOut, isBlocked() { goIn() }
        let time = now()
        let hour = Calendar.current.component(.hour, from: time)
        guard hour >= 23 || hour < 5, !isOut, lastNight.map({ time.timeIntervalSince($0) > 12 * 3600 }) ?? true else { return }
        if react(.sleeping) { lastNight = time }
    }

    /// Whether it may sit in the open island: not while it is outside, nor when it must not be seen.
    public var canSit: Bool { isAwake && !(isOut && mood.staysWhenOpen) && !isBlocked() }

    // MARK: Activities

    func feel(_ mood: CompanionMood, about id: ActivityID, tint: Color? = nil) {
        moods[id] = mood
        tints[id] = tint
        isOnCall = moods.values.contains(.calling)
        guard isAwake else { return }
        if case .watching(let end) = mood { comeBack(for: end, id: id) }
        react(mood, about: id)
    }

    func forget(_ id: ActivityID) {
        guard let mood = moods.removeValue(forKey: id) else { return }
        tints[id] = nil
        isOnCall = moods.values.contains(.calling)
        countdowns.removeValue(forKey: id)?.cancel()
        // Good or bad news outlive their activity, the rest makes no sense without it.
        if source == id, isOut, mood.rank == 2 || mood == .asking { finish() }
    }

    private func comeBack(for end: Date, id: ActivityID) {
        countdowns.removeValue(forKey: id)?.cancel()
        let wait = end.timeIntervalSince(now()) - Self.lastSeconds
        guard wait > 0 else { return }
        countdowns[id] = Task { [weak self, sleep] in
            try? await sleep(wait)
            guard !Task.isCancelled else { return }
            self?.react(.watching(until: end), about: id, for: Self.lastSeconds, isDue: true)
        }
    }

    // MARK: Coming and going

    @discardableResult
    public func react(_ mood: CompanionMood) -> Bool { react(mood, about: nil) }

    @discardableResult
    private func react(_ mood: CompanionMood, about id: ActivityID?, for time: TimeInterval? = nil, isDue: Bool = false) -> Bool {
        guard isAwake, !isBlocked(), !isOut || mood.rank >= self.mood.rank else { return false }
        if !isDue, let last = outings[mood.name], now().timeIntervalSince(last) < mood.pause { return false }
        outings[mood.name] = now()
        source = id
        self.mood = mood
        tint = id.flatMap { tints[$0] }
        // The last seconds of a timer are no time to yawn.
        gesture = isDue ? nil : .next(for: mood, after: gestures[mood.name])
        gestures[mood.name] = gesture
        since = now()
        isOut = true
        push(mood.kick)
        ending?.cancel()
        guard let duration = time ?? mood.duration else { return true }
        ending = Task { [weak self, sleep] in
            try? await sleep(duration)
            // Nobody leaves in the middle of a stroke.
            while !Task.isCancelled, self?.isPetted == true { try? await sleep(0.5) }
            guard !Task.isCancelled else { return }
            self?.finish(after: id)
        }
        return true
    }

    /// Goes back in, unless an answer is still awaited.
    private func finish(after done: ActivityID? = nil) {
        if let waiting = moods.first(where: { $0.value == .asking && $0.key != done }) {
            isOut = false
            if react(.asking, about: waiting.key) { return }
        }
        goIn()
    }

    private func push(_ strength: Double) {
        guard strength > 0 else { return }
        kick = strength
        kicks += 1
    }

    private func goIn() {
        if isOut { push(mood.kick * 0.6) }
        ending?.cancel()
        source = nil
        isOut = false
        isPetted = false
        stroke = 0
    }

    // MARK: Files

    func smellFile() { react(.eating) }

    func fileLeft(eaten: Bool) {
        guard isOut, mood == .eating else { return }
        if eaten { react(.gulping) } else { finish() }
    }

    // MARK: Pointer

    /// `bottom` is the lower edge of the island, `room` where it stands when it is in the island.
    /// Coordinates are those of the screen, upwards.
    public func pointerMoved(to point: CGPoint, bottom: CGFloat, room: CGRect? = nil, isOpen: Bool) {
        guard isAwake, let origin else { return }
        defer { lastPointer = point }
        if isOut {
            stopDwelling()
            let body = room ?? CGRect(x: origin.x - 24, y: bottom - 54, width: 48, height: 52)
            guard body.contains(point), !isOpen || mood.staysWhenOpen else {
                stroke = 0
                return
            }
            if let lastPointer { stroke += hypot(point.x - lastPointer.x, point.y - lastPointer.y) }
            if stroke > 70 { pet() }
        } else {
            let near = CGRect(x: origin.x - 90, y: bottom - 46, width: 180, height: 44)
            guard !isOpen, near.contains(point) else { return stopDwelling() }
            guard dwelling == nil else { return }
            dwelling = Task { [weak self, sleep] in
                try? await sleep(0.7)
                guard !Task.isCancelled else { return }
                self?.react(.curious)
            }
        }
    }

    private func stopDwelling() {
        dwelling?.cancel()
        dwelling = nil
    }

    private func pet() {
        if !isPetted {
            isPetted = true
            Feedback.play(.tick)
        }
        calming?.cancel()
        calming = Task { [weak self, sleep] in
            try? await sleep(1.4)
            guard !Task.isCancelled else { return }
            self?.isPetted = false
            self?.stroke = 0
        }
    }
}
