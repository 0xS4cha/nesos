import Foundation

/// The hours of a profile.
nonisolated public struct ProfileSchedule: Codable, Equatable, Sendable {
    /// Counted as `Calendar` does: 1 is Sunday.
    public var days: Set<Int>
    /// In minutes since midnight. An end before the start is on the next day.
    public var start: Int
    public var end: Int

    public static let office = ProfileSchedule(days: [2, 3, 4, 5, 6], start: 9 * 60, end: 18 * 60)

    /// A night belongs to the day it begins.
    public func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let day = parts.weekday, let hour = parts.hour, let minute = parts.minute else { return false }
        let time = hour * 60 + minute, yesterday = day == 1 ? 7 : day - 1
        if start < end { return days.contains(day) && time >= start && time < end }
        return (days.contains(day) && time >= start) || (days.contains(yesterday) && time < end)
    }

    /// A file can be edited by hand.
    var cleaned: Self? {
        let days = days.filter { (1...7).contains($0) }
        guard !days.isEmpty, (0..<1440).contains(start), (0..<1440).contains(end) else { return nil }
        return Self(days: days, start: start, end: end)
    }
}

/// What profiles can wait for.
nonisolated public struct ProfileConditions: Equatable, Sendable {
    public var focus: String?
    public var hasExternalDisplay: Bool
    public var date: Date

    public init(focus: String? = nil, hasExternalDisplay: Bool = false, date: Date = .now) {
        self.focus = focus
        self.hasExternalDisplay = hasExternalDisplay
        self.date = date
    }
}
