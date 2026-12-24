import Foundation
import NesosKit
import SwiftUI

/// A moment: Unix time in seconds, or a date such as `2027-01-31T18:00:00Z`.
nonisolated struct WidgetDate: Decodable, Equatable, Sendable {
    let date: Date

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let seconds = try? container.decode(Double.self) {
            guard (0...1e11).contains(seconds) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "The time is in seconds since 1970.")
            }
            date = Date(timeIntervalSince1970: seconds)
        } else {
            let text = try container.decode(String.self)
            guard let date = (try? Date(text, strategy: .iso8601)) ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Write the date as 2027-01-31T18:00:00Z.")
            }
            self.date = date
        }
    }
}

/// The time left, to the minute, then to the second in the last hour. It redraws only when its text changes.
nonisolated struct WidgetCountdown: TimelineSchedule {
    let end: Date

    static func left(until end: Date, at date: Date) -> Int { max(Int((end.timeIntervalSince(date) - 0.05).rounded(.up)), 0) }

    static func text(_ left: Int, locale: Locale = .current) -> String {
        guard left >= 3600 else { return CountdownText.format(left) }
        // Cut by hand: the format would round up.
        let isLong = left >= 86400
        let unit = isLong ? 3600 : 60
        let units: Set<Duration.UnitsFormatStyle.Unit> = isLong ? [.days, .hours] : [.hours, .minutes]
        return Duration.seconds(left / unit * unit).formatted(.units(allowed: units, width: .narrow).locale(locale))
    }

    /// The seconds left at the next change of the text.
    static func next(after left: Int) -> Int { left > 3600 ? left / 60 * 60 - 1 : left - 1 }

    func entries(from start: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        var date: Date? = start
        return AnyIterator {
            guard let current = date else { return nil }
            let left = Self.left(until: end, at: current)
            // SwiftUI never draws the last date of a schedule: one more, out of reach, lets 0:00 show.
            date = left > 0 ? end.addingTimeInterval(-Double(Self.next(after: left))) : current < .distantFuture ? .distantFuture : nil
            return current
        }
    }
}

/// The time spent, to the second, then to the hour after a day. It redraws only when its text changes.
nonisolated struct WidgetStopwatch: TimelineSchedule {
    let start: Date

    static func spent(since start: Date, at date: Date) -> Int { max(Int((date.timeIntervalSince(start) + 0.05).rounded(.down)), 0) }

    static func text(_ spent: Int, locale: Locale = .current) -> String {
        spent < 86400 ? CountdownText.format(spent) : WidgetCountdown.text(spent, locale: locale)
    }

    /// The seconds spent at the next change of the text.
    static func next(after spent: Int) -> Int { spent < 86400 ? spent + 1 : (spent / 3600 + 1) * 3600 }

    func entries(from start: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        var date = start
        return AnyIterator {
            defer { date = self.start.addingTimeInterval(Double(Self.next(after: Self.spent(since: self.start, at: date)))) }
            return date
        }
    }
}

/// A time that moves by itself, in place of a value.
nonisolated enum WidgetClock: Equatable, Sendable {
    case until(Date)
    case since(Date)

    /// The countdown wins when a script gives both.
    init?(until: WidgetDate?, since: WidgetDate?) {
        if let until { self = .until(until.date) } else if let since { self = .since(since.date) } else { return nil }
    }
}

/// A value of a widget, or a clock.
struct WidgetValue: View {
    let text: String
    let clock: WidgetClock?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ text: String?, clock: WidgetClock? = nil) {
        self.text = text ?? "–"
        self.clock = clock
    }

    var body: some View {
        switch clock {
        case .until(let until):
            TimelineView(WidgetCountdown(end: until)) { timeline in
                Text(verbatim: WidgetCountdown.text(WidgetCountdown.left(until: until, at: timeline.date)))
            }
        case .since(let start):
            TimelineView(WidgetStopwatch(start: start)) { timeline in
                Text(verbatim: WidgetStopwatch.text(WidgetStopwatch.spent(since: start, at: timeline.date)))
            }
        case nil:
            Text(verbatim: text)
                .contentTransition(reduceMotion ? .opacity : .numericText())
                .animation(.snappy(duration: 0.4), value: text)
        }
    }
}
