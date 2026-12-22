import EventKit
import Foundation
import NesosKit
import Testing
@testable import FeatureCalendar
@testable import FeatureClipboard
@testable import FeatureGitHub
@testable import FeatureTransfers

@MainActor
struct PagesTests {
    @Test func aShortPageKeepsTheHeightOfACard() {
        #expect(CardHeight.list(0, rowHeight: 32, spacing: 2) == CardHeight.row)
        #expect(CardHeight.list(1, rowHeight: 32, spacing: 2) == CardHeight.row)
        #expect(CardHeight.list(4, rowHeight: 32, spacing: 2) == 154)
    }

    @Test func aFeatureTellsTheHeightOfItsPage() throws {
        let page = try #require(ClipboardFeature().makeHomePages().first)
        #expect(page.height == CardHeight.row)
        #expect(!page.isIdle)
    }

    @Test func buildsHaveNoPageWithoutABuild() throws {
        let page = try #require(GitHubFeature().makeHomePages().first)
        #expect(page.isIdle)
    }

    @Test func aTransferTellsItsPace() throws {
        let start = Date.now
        let transfer = Transfer(id: UUID(), name: "film", url: nil, kind: .downloading, fraction: 0.6, bytes: 1000, started: start, firstFraction: 0.2)
        #expect(transfer.pace(at: start.addingTimeInterval(1)) == nil, "too early to tell")
        let pace = try #require(transfer.pace(at: start.addingTimeInterval(10)))
        #expect(abs(pace.secondsLeft - 10) < 0.001)
        #expect(abs(try #require(pace.bytesPerSecond) - 40) < 0.001)
    }

    @Test func aStalledTransferHasNoPace() {
        let transfer = Transfer(id: UUID(), name: "film", url: nil, kind: .downloading, fraction: 0.2, firstFraction: 0.2)
        #expect(transfer.pace(at: .now.addingTimeInterval(60)) == nil)
    }

    @Test func tomorrowTakesTheRoomThatTodayLeaves() {
        let store = EKEventStore(), model = CalendarModel()
        let events = (1...5).map { hour in
            let event = EKEvent(eventStore: store)
            event.startDate = .now.addingTimeInterval(Double(hour) * 3600)
            event.endDate = event.startDate.addingTimeInterval(1800)
            return CalendarEvent(event)
        }
        #expect(model.agenda.isEmpty)
        model.tomorrow = events
        #expect(model.agenda.tomorrow.count == 3)
        model.today = Array(events.prefix(2))
        #expect(model.agenda.tomorrow.count == 1)
        model.today = events
        #expect(model.agenda.today.count == 4)
        #expect(model.agenda.tomorrow.isEmpty)
    }
}
