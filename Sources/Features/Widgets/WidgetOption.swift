import Foundation

/// A text, or one for each language.
nonisolated struct LocalText: Codable, Equatable, Sendable {
    let texts: [String: String]

    init(_ text: String) { texts = ["en": text] }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            texts = ["en": text]
        } else {
            texts = try container.decode([String: String].self)
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(texts)
    }

    func text(in language: String = GalleryWidget.language) -> String { texts[language] ?? texts["en"] ?? "" }
}

/// Something the user can set in a widget. The script reads it in `NESOS_OPTION_<id>`.
nonisolated struct WidgetOption: Codable, Identifiable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case text, choice, list, dates, zones, secret }

    struct Choice: Codable, Equatable, Sendable {
        let value: String
        var title: LocalText?
        var name: String { title?.text() ?? value }
    }

    let id: String
    let type: Kind
    let title: LocalText
    var help: LocalText?
    let `default`: String
    var choices: [Choice]?

    var isSafe: Bool { id.wholeMatch(of: /[A-Z][A-Z0-9_]{0,30}/) != nil }

    var variable: String { "NESOS_OPTION_\(id)" }

    /// What can be passed to a script: no control characters, and one line where one is expected.
    func clean(_ value: String) -> String {
        let isSingle = [.text, .choice, .secret].contains(type)
        let scalars = value.unicodeScalars.filter { $0.properties.generalCategory != .control || ($0 == "\n" && !isSingle) }
        return String(String(String.UnicodeScalarView(scalars)).prefix(2000))
    }

    static func lines(_ value: String) -> [String] { value.split(separator: "\n").map(String.init) }
}

/// One line of a list of dates: `2027-06-21 Summer`.
nonisolated struct NamedDay: Equatable, Sendable {
    var day: Date
    var name: String

    init(day: Date, name: String) {
        self.day = day
        self.name = name
    }

    init?(_ line: String) {
        let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
        let numbers = parts[0].split(separator: "-").compactMap { Int($0) }
        guard numbers.count == 3,
              let day = Calendar.gregorian.date(from: DateComponents(year: numbers[0], month: numbers[1], day: numbers[2], hour: 12))
        else { return nil }
        self.init(day: day, name: parts.count > 1 ? String(parts[1]) : "")
    }

    var line: String {
        let parts = Calendar.gregorian.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d ", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0) + name
    }
}

private extension Calendar {
    nonisolated static var gregorian: Calendar { Calendar(identifier: .gregorian) }
}
