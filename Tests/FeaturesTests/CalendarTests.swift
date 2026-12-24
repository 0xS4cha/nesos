import EventKit
import Foundation
import NesosKit
import Testing
@testable import FeatureCalendar

@MainActor
struct CalendarTests {
    private let store = EKEventStore()

    private func event(_ title: String, in minutes: Double, lasting length: Double = 60) -> CalendarEvent {
        let event = EKEvent(eventStore: store)
        event.title = title
        event.startDate = .now.addingTimeInterval(minutes * 60)
        event.endDate = event.startDate.addingTimeInterval(length * 60)
        return CalendarEvent(event)
    }

    @Test func cancelledAndDeclinedEventsAreOff() {
        #expect(CalendarFeature.isOn(.none, answer: nil) && CalendarFeature.isOn(.confirmed, answer: .tentative))
        #expect(!CalendarFeature.isOn(.canceled, answer: .accepted) && !CalendarFeature.isOn(.confirmed, answer: .declined))
    }

    @Test func aLongMeetingDoesNotHideTheNextOne() {
        let events = [event("Workshop", in: -90, lasting: 240), event("Review", in: 20)]
        #expect(CalendarFeature.next(in: events, at: .now)?.title == "Review")
        #expect(CalendarFeature.next(in: [event("Now", in: -2)], at: .now)?.title == "Now")
        #expect(CalendarFeature.next(in: [event("Workshop", in: -90, lasting: 240)], at: .now) == nil)
    }

    @Test func anEventJustAfterMidnightIsAnnouncedBefore() {
        let night = event("Call", in: 0), start = night.start
        #expect(CalendarFeature.upcoming(in: [], and: [night], at: start.addingTimeInterval(-300), lead: 600)?.title == "Call")
        #expect(CalendarFeature.upcoming(in: [], and: [night], at: start.addingTimeInterval(-900), lead: 600) == nil)
        #expect(CalendarFeature.upcoming(in: [night], and: [], at: start.addingTimeInterval(200), lead: 600)?.title == "Call")
        #expect(CalendarFeature.upcoming(in: [night], and: [], at: start.addingTimeInterval(400), lead: 600) == nil)
    }

    @Test func theLockScreenShowsNothingWithoutAnEvent() {
        let feature = CalendarFeature()
        feature.model.access = .fullAccess
        #expect(feature.makeLockItems().isEmpty)
        feature.model.today = [event("Review", in: 20)]
        #expect(feature.makeLockItems().first?.rank == .event)
        feature.model.access = .denied
        #expect(feature.makeLockItems().isEmpty)
    }
}
