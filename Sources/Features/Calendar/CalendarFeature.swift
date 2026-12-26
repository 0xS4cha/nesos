import AppKit
import EventKit
import NesosKit
import os
import Observation
import SwiftUI

public final class CalendarFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "calendar",
        name: "Calendar",
        systemImage: "calendar",
        summary: "Your next event shortly before it starts, with a Join button for video calls.",
        category: .time,
        tint: .red
    )

    static let leadMinutes = Setting.feature("calendar", "leadMinutes", default: 10)

    private let store = EKEventStore()
    let model = CalendarModel()
    private var context: IslandContext?

    public init() {}

    public var permissions: [Permission] {
        [Permission(
            id: "calendars",
            title: "Calendars",
            reason: "To show your next event before it starts.",
            systemImage: "calendar",
            isGranted: { EKEventStore.authorizationStatus(for: .event) == .fullAccess },
            request: {
                if EKEventStore.authorizationStatus(for: .event) == .notDetermined {
                    Task { _ = try? await EKEventStore().requestFullAccessToEvents() }
                } else {
                    Permission.openPrivacySettings("Privacy_Calendars")
                }
            }
        )]
    }

    public func run(in context: IslandContext) async {
        model.access = EKEventStore.authorizationStatus(for: .event)
        if model.access == .notDetermined {
            _ = try? await store.requestFullAccessToEvents()
            model.access = EKEventStore.authorizationStatus(for: .event)
        }
        guard model.access == .fullAccess else {
            context.logger.notice("No calendar access")
            // It can be given later, in System Settings.
            while !Task.isCancelled, EKEventStore.authorizationStatus(for: .event) != .fullAccess {
                try? await Task.sleep(for: .seconds(5))
            }
            guard !Task.isCancelled else { return }
            store.reset()
            return await run(in: context)
        }

        self.context = context
        let observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        while !Task.isCancelled {
            refresh()
            try? await Task.sleep(for: .seconds(30))
        }
        NotificationCenter.default.removeObserver(observer)
        self.context = nil
    }

    public func makeHomeWidget() -> AnyView? {
        guard model.access == .fullAccess else { return nil }
        return AnyView(AgendaView(model: model))
    }

    public var pageHeight: CGFloat? { AgendaView.height(for: model.agenda) }

    public func makeHomeTiles() -> [HomeTile] {
        guard model.access == .fullAccess else { return [] }
        return [HomeTile(id: "calendar", title: String(localized: "Next event"), systemImage: "calendar") { [model] size in
            EventTile(model: model, size: size)
        }]
    }

    /// The first that has not started, or that starts now: a long meeting must not hide what follows.
    static func next(in events: [CalendarEvent], at now: Date) -> CalendarEvent? {
        events.first { now.timeIntervalSince($0.start) < 300 }
    }

    /// The one to announce. Just before midnight, it can be one of tomorrow.
    static func upcoming(in today: [CalendarEvent], and tomorrow: [CalendarEvent], at now: Date, lead: TimeInterval) -> CalendarEvent? {
        (today + tomorrow).first { $0.start.timeIntervalSince(now) <= lead && now.timeIntervalSince($0.start) < 300 }
    }

    public func makeLockItems() -> [LockItem] {
        guard model.access == .fullAccess, let event = Self.next(in: model.today, at: .now) else { return [] }
        let showsTitle = IslandSettings.showsEventTitlesWhenLocked.value
        return [LockItem(id: descriptor.id, rank: .event, title: String(localized: "Next event")) {
            Image(systemName: "calendar").font(.system(size: 19, weight: .medium)).foregroundStyle(event.color)
        } card: {
            HStack(spacing: 14) {
                Capsule().fill(event.color).frame(width: 4, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: showsTitle ? event.title : String(localized: "Next event")).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Text(verbatim: event.start.formatted(date: .omitted, time: .shortened) + " – " + event.end.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 13)).foregroundStyle(.ink(.soft))
                }
                Spacer(minLength: 8)
                if event.start.timeIntervalSinceNow < 3600 {
                    StartsIn(date: event.start).font(.system(size: 20, weight: .light)).fixedSize()
                } else {
                    Text(event.start, style: .time).font(.system(size: 28, weight: .light)).fixedSize()
                }
            }
        }]
    }

    public var settingsTexts: [LocalizedStringResource] { ["Show the next event"] }

    public func makeSettingsView() -> AnyView? {
        AnyView(CalendarSettings(model: model))
    }

    /// Neither cancelled nor declined by the user.
    static func isOn(_ status: EKEventStatus, answer: EKParticipantStatus?) -> Bool { status != .canceled && answer != .declined }

    private func refresh() {
        guard let context else { return }
        let now = Date.now
        let startOfDay = Calendar.current.startOfDay(for: now)
        let endOfDay = Calendar.current.date(byAdding: .day, value: 1, to: startOfDay) ?? startOfDay.addingTimeInterval(86_400)
        let endOfTomorrow = Calendar.current.date(byAdding: .day, value: 2, to: startOfDay) ?? endOfDay.addingTimeInterval(86_400)
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-3600), end: endOfTomorrow, calendars: nil)
        let events = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now }
            .filter { event in Self.isOn(event.status, answer: event.attendees?.first(where: \.isCurrentUser)?.participantStatus) }
            .sorted { $0.startDate < $1.startDate }
            .map(CalendarEvent.init)
        model.today = events.filter { $0.start < endOfDay }
        model.tomorrow = events.filter { $0.start >= endOfDay }

        let lead = TimeInterval(Self.leadMinutes.value * 60)
        if let next = Self.upcoming(in: model.today, and: model.tomorrow, at: now, lead: lead) {
            context.present(.upcoming(next))
        } else {
            context.dismiss("next")
        }
    }
}

struct CalendarEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let color: Color
    let joinURL: URL?

    init(_ event: EKEvent) {
        id = event.eventIdentifier ?? UUID().uuidString
        title = event.title ?? "Event"
        start = event.startDate
        end = event.endDate
        color = event.calendar.map { Color(nsColor: $0.color) } ?? .red
        joinURL = Self.meetingURL(in: [event.url?.absoluteString, event.location, event.notes])
    }

    private static func meetingURL(in fields: [String?]) -> URL? {
        let hosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "facetime.apple.com", "whereby.com"]
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for field in fields.compactMap(\.self) {
            for match in detector.matches(in: field, range: NSRange(field.startIndex..., in: field)) {
                if let url = match.url, let host = url.host(), hosts.contains(where: host.hasSuffix) {
                    return url
                }
            }
        }
        return nil
    }
}

@Observable
final class CalendarModel {
    var today: [CalendarEvent] = []
    var tomorrow: [CalendarEvent] = []

    struct Agenda: Equatable {
        var today: [CalendarEvent]
        var tomorrow: [CalendarEvent]
        var isEmpty: Bool { today.isEmpty && tomorrow.isEmpty }
    }

    /// As much as the page can show. Tomorrow only takes the room that today leaves, title included.
    var agenda: Agenda {
        let today = Array(today.prefix(4))
        return Agenda(today: today, tomorrow: Array(tomorrow.prefix(max(3 - today.count, 0))))
    }
    var access: EKAuthorizationStatus = .notDetermined
}

private extension IslandActivity {
    static func upcoming(_ event: CalendarEvent) -> Self {
        IslandActivity(key: "next", priority: .high, accent: event.color, compactWidth: 76) {
            Image(systemName: event.joinURL == nil ? "calendar" : "video.fill")
                .foregroundStyle(event.color)
        } trailing: {
            StartsIn(date: event.start)
        } expanded: {
            UpcomingEvent(event: event)
        }
        .fitted(to: CardHeight.row)
        .peek { Text(verbatim: event.title) }
        .announcing()
    }
}

private struct StartsIn: View {
    let date: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { timeline in
            let minutes = Int(date.timeIntervalSince(timeline.date) / 60)
            Text(minutes > 0 ? "in \(minutes) min" : "now")
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

private struct UpcomingEvent: View {
    let event: CalendarEvent

    var body: some View {
        ActivityCard(Text(verbatim: event.title)) {
            CardIcon(systemImage: event.joinURL == nil ? "calendar" : "video.fill", tint: event.color)
        } detail: {
            Text(verbatim: event.start.formatted(date: .omitted, time: .shortened) + " – " + event.end.formatted(date: .omitted, time: .shortened))
        } actions: {
            StartsIn(date: event.start)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(event.color)
                .fixedSize()
                .padding(.trailing, 4)
            if let url = event.joinURL {
                CardButton("Join", systemImage: "video.fill", tint: .green) { NSWorkspace.shared.open(url) }
            } else {
                RoundButton(systemImage: "arrow.up.right", help: "Open Calendar", size: 34, action: openCalendar)
            }
        }
    }
}

private func openCalendar() {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
    NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
}

private struct EventTile: View {
    let model: CalendarModel
    let size: HomeTile.Size

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let events = model.today.filter { $0.end > timeline.date }
            if let event = events.first {
                HStack(spacing: 0) {
                    face(event)
                    if size == .full {
                        if let url = event.joinURL {
                            Button("Join") { NSWorkspace.shared.open(url) }.buttonStyle(.bordered).controlSize(.small).padding(.trailing, 10)
                        }
                        if events.count > 1 {
                            Rectangle().fill(.surface(.control)).frame(width: 1).padding(.vertical, 12)
                            face(events[1])
                        }
                    }
                }
            } else {
                TileFace(systemImage: "calendar", tint: .red, title: Text("Today")) {
                    Text("Nothing else today").font(.system(size: 13, weight: .medium)).foregroundStyle(.ink(.quiet))
                }
            }
        }
    }

    private func face(_ event: CalendarEvent) -> some View {
        TileFace(
            systemImage: "calendar", tint: event.color, title: Text(event.start, format: .dateTime.hour().minute()),
            detail: size == .small ? nil : Text(verbatim: event.start.formatted(.relative(presentation: .numeric)))
        ) {
            Text(verbatim: event.title).font(.system(size: size == .small ? 13 : 15, weight: .semibold))
        }
    }
}

private struct AgendaView: View {
    let model: CalendarModel

    private static let rowHeight: CGFloat = 28
    private static let titleHeight: CGFloat = 16
    private static let spacing: CGFloat = 7

    static func height(for agenda: CalendarModel.Agenda) -> CGFloat {
        let rows = agenda.today.count + agenda.tomorrow.count
        return CardHeight.list(rows, rowHeight: rowHeight, spacing: spacing, padding: 6) + (agenda.tomorrow.isEmpty ? 0 : titleHeight + spacing)
    }

    var body: some View {
        let agenda = model.agenda
        if agenda.isEmpty {
            EmptyPage(systemImage: "calendar", text: "Nothing else today, nothing tomorrow") {
                CardButton("Open Calendar", action: openCalendar)
            }
        } else {
            VStack(alignment: .leading, spacing: Self.spacing) {
                ForEach(agenda.today, content: row)
                if !agenda.tomorrow.isEmpty {
                    Text("Tomorrow")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.ink(.quiet))
                        .frame(height: Self.titleHeight)
                    ForEach(agenda.tomorrow, content: row)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func row(_ event: CalendarEvent) -> some View {
        HStack(spacing: 10) {
            Capsule().fill(event.color).frame(width: 3, height: 24)
            Text(event.start, format: .dateTime.hour().minute())
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.ink(.soft))
                .frame(minWidth: 40, alignment: .leading)
            Text(verbatim: event.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 8)
            Text(verbatim: Duration.seconds(event.end.timeIntervalSince(event.start)).formatted(.units(allowed: [.hours, .minutes], width: .narrow)))
                .font(.system(size: 12))
                .foregroundStyle(.ink(.quiet))
            if let url = event.joinURL {
                Button { NSWorkspace.shared.open(url) } label: {
                    Text("Join")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(.green.opacity(0.85), in: .capsule)
                }
                .buttonStyle(PressStyle())
            }
        }
        .frame(height: Self.rowHeight)
    }
}

private struct CalendarSettings: View {
    let model: CalendarModel
    @AppStorage(CalendarFeature.leadMinutes.key) private var lead = CalendarFeature.leadMinutes.defaultValue

    var body: some View {
        Picker("Show the next event", selection: $lead) {
            ForEach([5, 10, 15, 30], id: \.self) { Text("\($0) min before").tag($0) }
        }
        .findable("Show the next event")
        if model.access == .denied || model.access == .restricted {
            LabeledContent("Calendar access is off") {
                Button("Open Privacy Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                }
            }
        }
    }
}
