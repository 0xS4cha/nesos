import Foundation
import Observation

/// How far two fingers pull the island: positive downwards. Zero when nobody touches it.
@MainActor
@Observable
public final class IslandPull {
    public var distance: CGFloat = 0
    public init() {}
}

/// A vertical swipe with two fingers. A short flick counts as much as a long pull.
nonisolated public struct IslandSwipe: Sendable {
    public enum Outcome: Sendable { case up, down }

    public static let threshold: CGFloat = 40

    public private(set) var travel: CGFloat = 0
    private var side: CGFloat = 0
    private var velocity: CGFloat = 0
    private var lastTime: TimeInterval?

    public init() {}

    /// Down is positive.
    public mutating func add(x: CGFloat, y: CGFloat, at time: TimeInterval) {
        side += abs(x)
        travel += y
        if let lastTime, time > lastTime {
            let speed = y / (time - lastTime)
            velocity = velocity * 0.6 + speed * 0.4
        }
        lastTime = time
    }

    /// Sideways, the fingers change page.
    public var isVertical: Bool { abs(travel) >= side }

    /// What lifting the fingers now would do.
    public func outcome(at time: TimeInterval) -> Outcome? {
        guard isVertical else { return nil }
        // Fingers that stopped before lifting no longer carry their speed.
        let isMoving = lastTime.map { time - $0 < 0.08 } ?? false
        let projected = travel + (isMoving ? velocity * 0.12 : 0)
        if projected > Self.threshold { return .down }
        if projected < -Self.threshold { return .up }
        return nil
    }

    /// Gives way less and less, and never beyond `limit`.
    public static func resistance(_ distance: CGFloat, limit: CGFloat) -> CGFloat {
        guard limit > 0 else { return 0 }
        return limit * (1 - 1 / (abs(distance) * 0.55 / limit + 1))
    }
}
