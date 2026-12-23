import Foundation
import NesosKit
import SwiftUI

/// Something worth a look. A script prints it for as long as it is true: Nesos shows it once.
nonisolated struct WidgetAlert: Decodable, Equatable, Sendable {
    static let maximum = 5

    /// What makes it the same alert from one run to the next. The title when there is none.
    var id: String?
    var title: WidgetText
    var text: WidgetText?
    var icon: String?
    var color: WidgetColor?

    var key: String { String((id ?? title.text).prefix(200)) }
}

/// Which alerts of a widget were already shown.
nonisolated struct AlertMemory: Codable, Equatable, Sendable {
    /// One that goes away and comes back within this time stays quiet, such as a site that comes and goes.
    static let quiet: TimeInterval = 3600
    static let gap: TimeInterval = 60
    static let hourly = 6

    /// When each one was last true.
    private var seen: [String: Date] = [:]
    private var shown: [Date] = []

    /// What was already there before the widget was on is no news.
    init(knowing alerts: [WidgetAlert], at now: Date = .now) {
        for alert in alerts { seen[alert.key] = now }
    }

    /// The alerts to show now. Those that come too soon after others are kept for a later run, if they still hold.
    mutating func take(_ alerts: [WidgetAlert], isMuted: Bool = false, at now: Date = .now) -> [WidgetAlert] {
        // A clock set back must not keep them quiet for long.
        shown.removeAll { now.timeIntervalSince($0) >= 3600 || $0 > now }
        let fresh = alerts.filter { seen[$0.key] == nil }
        let isTooSoon = shown.count >= Self.hourly || shown.last.map { now.timeIntervalSince($0) < Self.gap } ?? false
        let waits = !fresh.isEmpty && isTooSoon && !isMuted
        for alert in alerts where !waits || seen[alert.key] != nil { seen[alert.key] = now }
        seen = seen.filter { now.timeIntervalSince($0.value) < Self.quiet && $0.value <= now }
        guard !fresh.isEmpty, !waits, !isMuted else { return [] }
        shown.append(now)
        return fresh
    }
}

extension IslandActivity {
    /// Several at once make one: the first, and how many more.
    static func alerts(_ alerts: [WidgetAlert], of script: WidgetScript, content: WidgetContent) -> Self? {
        guard let first = alerts.first else { return nil }
        let icon = Symbol.valid(first.icon) ?? Symbol.valid(content.icon) ?? "bell.fill"
        let tint = (first.color ?? content.color ?? .white).tint
        let line = [first.title.text, first.text?.text].compactMap { $0 }.joined(separator: " · ")
        return IslandActivity(key: "alert-\(script.id)", priority: .critical, lifetime: .transient(.seconds(6)), accent: tint) {
            Image(systemName: icon).foregroundStyle(tint)
        } trailing: {
            if alerts.count > 1 { Text(verbatim: "+\(alerts.count - 1)").foregroundStyle(tint) }
        }
        .peek { Text(verbatim: line) }
        .announcing()
        .opening(page: FeatureID("widgets/\(script.id)"))
        .hiddenOnLockScreen()
    }
}
