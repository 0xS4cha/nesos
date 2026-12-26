import CoreGraphics
import Foundation

/// The eyes of the companion after the pointer: they take a moment to get there, and blink when it goes too fast.
nonisolated struct CompanionGaze {
    /// Where the eyes are: right and down are positive, 1 is as far as they go. Nil until there is something to look at.
    private(set) var eyes: CGPoint?
    /// From 0 to 1, how much a moving pointer distracts it from what it does.
    private(set) var attention = 0.0
    private var pointer = CGPoint.zero
    private var time: TimeInterval = 0
    private var moved: TimeInterval = -.infinity
    private var blink: TimeInterval = -.infinity

    /// In points per second.
    private static let tooFast = 2600.0
    private static let blinkLength = 0.16
    private static let interest = 1.5

    init(eyes: CGPoint? = nil) { self.eyes = eyes }

    var isBlinking: Bool { time < blink + Self.blinkLength }
    /// Whether the pointer moved a moment ago.
    var isFollowing: Bool { time - moved < Self.interest }

    /// `pointer` and `middle`, its own place, are on the screen, upwards. `time` is in seconds, from anywhere.
    mutating func follow(_ pointer: CGPoint, from middle: CGPoint, at time: TimeInterval) {
        let step = time - self.time
        defer {
            self.pointer = pointer
            self.time = time
        }
        let away = CGPoint(x: pointer.x - middle.x, y: middle.y - pointer.y)
        let distance = hypot(away.x, away.y)
        let reach = distance < 1 ? 0 : (1 - exp(-distance / 110)) / distance
        let target = CGPoint(x: away.x * reach, y: away.y * reach)
        // The first look, or one after a long pause, has nothing to start from.
        guard let eyes, step > 0, step < 0.5 else {
            if self.eyes == nil || step >= 0.5 { self.eyes = target }
            return
        }
        let speed = hypot(pointer.x - self.pointer.x, pointer.y - self.pointer.y) / step
        if speed > 4 { moved = time }
        if speed > Self.tooFast, time > blink + 0.7 { blink = time }
        let ease = 1 - exp(-step * 13)
        self.eyes = CGPoint(x: eyes.x + (target.x - eyes.x) * ease, y: eyes.y + (target.y - eyes.y) * ease)
        attention += ((time - moved < Self.interest ? 1 : 0) - attention) * (1 - exp(-step * 6))
    }
}
