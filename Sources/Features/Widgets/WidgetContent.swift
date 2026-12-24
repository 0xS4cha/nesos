import Foundation
import SwiftUI

/// What a script prints: one JSON object, every key optional.
nonisolated struct WidgetContent: Decodable, Equatable, Sendable {
    struct Row: Decodable, Equatable, Sendable {
        var label: WidgetText
        var value: WidgetText?
        /// A countdown, in place of the value.
        var until: WidgetDate?
        /// The time spent since then, in place of the value.
        var since: WidgetDate?
        var icon: String?
        /// In place of the icon.
        var image: WidgetPicture?
        var color: WidgetColor?
        var progress: Double?
        var url: WidgetLink?
        var action: String?

        var clock: WidgetClock? { WidgetClock(until: until, since: since) }
    }

    /// A line to type in. The script runs again with the action, then the text, as its arguments.
    struct Input: Decodable, Equatable, Sendable {
        var placeholder: WidgetText?
        var action: String

        static let maximumLength = 1000
    }

    struct Action: Decodable, Equatable, Sendable {
        var title: WidgetText
        var action: String?
        var url: WidgetLink?
    }

    static let maximumRows = 20
    static let maximumButtons = 3
    static let maximumPoints = 120
    static let refreshRange = 5.0...86400

    var title: WidgetText?
    var icon: String?
    /// A cover or a photo, beside the value.
    var image: WidgetPicture?
    var color: WidgetColor?
    var value: WidgetText?
    /// A countdown, in place of the value.
    var until: WidgetDate?
    /// The time spent since then, in place of the value.
    var since: WidgetDate?
    var caption: WidgetText?
    /// What the closed island shows, when the value is too long for it.
    var compact: WidgetText?
    /// A paragraph, above the rows.
    var text: WidgetText?
    var input: Input?
    var progress: Double?
    var chart: [Double]?
    var rows: [Row]?
    var buttons: [Action]?
    var refresh: Double?
    /// Keeps its rhythm even when nothing shows it, such as to build a chart.
    var background: Bool?
    var alerts: [WidgetAlert]?

    var interval: Duration {
        .seconds(min(max(refresh ?? 60, Self.refreshRange.lowerBound), Self.refreshRange.upperBound))
    }

    /// The few characters that fit beside the notch.
    var glance: String? {
        (compact ?? value ?? rows?.first?.value).map { String($0.text.prefix(16)) }
    }

    var clock: WidgetClock? { WidgetClock(until: until, since: since) }

    /// The clock of the closed island, unless the script gave it a text.
    var glanceClock: WidgetClock? {
        guard compact == nil else { return nil }
        return clock ?? (value == nil ? rows?.first?.clock : nil)
    }

    /// The moments a countdown ends: the script then has something new to say.
    var ends: [Date] { ([until] + (rows ?? []).map(\.until)).compactMap { $0?.date } }

    var hasValues: Bool { value != nil || clock != nil || caption != nil || progress != nil || chart != nil }

    /// The chart scaled to 0...1, lowest to highest.
    var points: [Double] {
        let values = (chart ?? []).suffix(Self.maximumPoints)
        guard let low = values.min(), let high = values.max() else { return [] }
        let range = high - low
        // Numbers so far apart that their difference is out of reach.
        guard range.isFinite else { return values.map { ($0 / 4 - low / 4) / (high / 4 - low / 4) } }
        return values.map { range > 0 ? ($0 - low) / range : 0.5 }
    }

    struct KeyedRow: Identifiable {
        let id: String
        let row: Row
    }

    /// Known by their label, rows can move when their order changes. Labels used twice are counted.
    static func keyed(_ rows: [Row]) -> [KeyedRow] {
        var seen: [String: Int] = [:]
        return rows.map { row in
            let count = seen[row.label.text, default: 0]
            seen[row.label.text] = count + 1
            return KeyedRow(id: "\(count) \(row.label.text)", row: row)
        }
    }

    static func read(_ data: Data) throws(WidgetFailure) -> WidgetContent {
        guard !data.allSatisfy({ $0 <= 0x20 }) else { throw .invalid(String(localized: "The script printed nothing.")) }
        do {
            var content = try JSONDecoder().decode(WidgetContent.self, from: data)
            content.rows = content.rows.map { Array($0.prefix(maximumRows)) }
            content.alerts = content.alerts.map { Array($0.prefix(WidgetAlert.maximum)) }
            content.buttons = content.buttons.map { Array($0.prefix(maximumButtons)) }
            return content
        } catch let error as DecodingError {
            throw .invalid(explain(error))
        } catch {
            throw .invalid(error.localizedDescription)
        }
    }

    private static func explain(_ error: DecodingError) -> String {
        func path(_ context: DecodingError.Context, _ last: (any CodingKey)? = nil) -> String {
            (context.codingPath + (last.map { [$0] } ?? []))
                .map { key in key.intValue.map { "[\($0)]" } ?? key.stringValue }
                .joined(separator: ".")
        }
        switch error {
        case .keyNotFound(let key, let context): return String(localized: "Missing key: \(path(context, key))")
        case .typeMismatch(_, let context), .valueNotFound(_, let context):
            return String(localized: "Wrong type: \(path(context))")
        case .dataCorrupted(let context):
            return context.codingPath.isEmpty
                ? String(localized: "The script did not print valid JSON.") : "\(path(context)): \(context.debugDescription)"
        @unknown default: return error.localizedDescription
        }
    }
}

nonisolated enum WidgetFailure: Error, Equatable {
    case invalid(String)
    case failed(Int32, String)
    case timedOut
    case notStarted(String)

    var message: String {
        switch self {
        case .invalid(let reason), .notStarted(let reason): reason
        case .timedOut: String(localized: "The script took more than 10 seconds.")
        case .failed(let status, let errors):
            errors.split(separator: "\n").last.map { String($0.prefix(300)) }
                ?? String(localized: "The script ended with status \(Int(status)).")
        }
    }
}

/// Text, or a number shown as it is.
nonisolated struct WidgetText: Decodable, Equatable, Sendable {
    let text: String

    init(_ text: String) { self.text = text }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            self.text = String(text.prefix(4000))
        } else if let number = try? container.decode(Int.self) {
            text = number.formatted()
        } else {
            text = try container.decode(Double.self).formatted()
        }
    }
}

nonisolated struct WidgetLink: Decodable, Equatable, Sendable {
    let url: URL

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()), url.host() != nil else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Only http and https links work.")
        }
        self.url = url
    }
}

nonisolated enum WidgetColor: String, Codable, Sendable {
    case white, red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple, pink

    var tint: Color {
        switch self {
        case .white: .white
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .mint: .mint
        case .teal: .teal
        case .cyan: .cyan
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        }
    }
}
