import SwiftUI

/// Time since a date. Takes only the room it needs, unlike `Text(_:style: .timer)`.
public struct ElapsedText: View {
    let start: Date

    public init(since start: Date) { self.start = start }

    public var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { timeline in
            Text(verbatim: CountdownText.format(max(Int(timeline.date.timeIntervalSince(start) + 0.05), 0))).monospacedDigit()
        }
    }
}

/// A countdown whose digits roll. Takes only the room it needs, unlike `Text(timerInterval:)`.
public struct CountdownText: View {
    let end: Date
    let isQuiet: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Rolling costs a redraw at full rate for part of every second. `isQuiet` keeps it for the
    /// last ten seconds: use it where the time stays on screen all along.
    public init(until end: Date, isQuiet: Bool = false) {
        self.end = end
        self.isQuiet = isQuiet
    }

    public var body: some View {
        // Ticks on the second of the end, so that 0:00 falls right.
        let start = end.addingTimeInterval(-max(end.timeIntervalSinceNow, 0).rounded(.up) - 1)
        TimelineView(.periodic(from: start, by: 1)) { timeline in
            let left = Self.secondsLeft(until: end, at: timeline.date)
            let rolls = !reduceMotion && (!isQuiet || left < 10)
            Text(verbatim: Self.format(left))
                .monospacedDigit()
                .contentTransition(!rolls ? .identity : .numericText(countsDown: true))
                .animation(rolls ? .snappy(duration: 0.3) : nil, value: left)
        }
    }

    nonisolated static func secondsLeft(until end: Date, at date: Date) -> Int {
        max(Int((end.timeIntervalSince(date) - 0.05).rounded(.up)), 0)
    }

    nonisolated public static func format(_ seconds: Int) -> String {
        let (hours, minutes) = (seconds / 3600, seconds / 60 % 60)
        let tail = String(format: "%02d", seconds % 60)
        return hours > 0 ? "\(hours):\(String(format: "%02d", minutes)):\(tail)" : "\(minutes):\(tail)"
    }
}
