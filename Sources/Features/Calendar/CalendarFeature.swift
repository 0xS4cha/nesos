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
            await untilCancelled()
            return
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
                        .font(.system(size: 13)).foregroundStyle(.white.opacity(0.65))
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

    public func makeSettingsView() -> AnyView? {
        AnyView(CalendarSettings(model: model))
    }

    private func refresh() {
        guard let context else { return }
        let now = Date.now
        let endOfDay = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400)
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-3600), end: endOfDay, calendars: nil)
        model.today = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .map(CalendarEvent.init)

        let lead = TimeInterval(Self.leadMinutes.value * 60)
        if let next = model.today.first(where: { $0.start.timeIntervalSince(now) <= lead && now.timeIntervalSince($0.start) < 300 }) {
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
        HStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 2).fill(event.color).frame(width: 4, height: 50)
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                Text(event.start.formatted(date: .omitted, time: .shortened) + " – " + event.end.formatted(date: .omitted, time: .shortened))
                    .foregroundStyle(.secondary)
                StartsIn(date: event.start)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(event.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer()
            if let url = event.joinURL {
                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    Label("Join", systemImage: "video.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 11)
                        .background(Color.green, in: .capsule)
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxHeight: .infinity)
    }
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
                            Rectangle().fill(.white.opacity(0.12)).frame(width: 1).padding(.vertical, 12)
                            face(events[1])
                        }
                    }
                }
            } else {
                TileFace(systemImage: "calendar", tint: .red, title: Text("Today")) {
                    Text("Nothing else today").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.5))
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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.today.isEmpty {
                Label("Nothing else today", systemImage: "calendar")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            ForEach(model.today.prefix(4)) { event in
                HStack(spacing: 10) {
                    Capsule().fill(event.color).frame(width: 3, height: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Text(event.start.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let url = event.joinURL {
                        Button("Join") { NSWorkspace.shared.open(url) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct CalendarSettings: View {
    let model: CalendarModel
    @AppStorage(CalendarFeature.leadMinutes.key) private var lead = CalendarFeature.leadMinutes.defaultValue

    var body: some View {
        Picker("Show the next event", selection: $lead) {
            ForEach([5, 10, 15, 30], id: \.self) { Text("\($0) min before").tag($0) }
        }
        if model.access == .denied || model.access == .restricted {
            LabeledContent("Calendar access is off") {
                Button("Open Privacy Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                }
            }
        }
    }
}
