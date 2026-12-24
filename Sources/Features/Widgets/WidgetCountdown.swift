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

/// A value of a widget, or the time left until a moment.
struct WidgetValue: View {
    let text: String
    let until: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ text: String?, until: Date? = nil) {
        self.text = text ?? "–"
        self.until = until
    }

    var body: some View {
        if let until {
            TimelineView(WidgetCountdown(end: until)) { timeline in
                Text(verbatim: WidgetCountdown.text(WidgetCountdown.left(until: until, at: timeline.date)))
            }
        } else {
            Text(verbatim: text)
                .contentTransition(reduceMotion ? .opacity : .numericText())
                .animation(.snappy(duration: 0.4), value: text)
        }
    }
}
