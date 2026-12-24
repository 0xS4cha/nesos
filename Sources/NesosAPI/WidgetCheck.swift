import Foundation

/// Reads what a widget prints as Nesos does, and says what is wrong with it, key by key.
/// Nesos stops at the first error: here they all come at once.
nonisolated public struct WidgetCheck: Equatable, Sendable {
    public struct Problem: Equatable, Sendable, CustomStringConvertible {
        /// Where, such as `rows[2].label`. Empty for the whole object.
        public let path: String
        public let message: String
        public var description: String { path.isEmpty ? message : "\(path): \(message)" }
    }

    /// Nesos shows none of the widget, or only by luck: it puts up with a comma too many, `jq` does not.
    public private(set) var errors: [Problem] = []
    /// Nesos leaves something out, or changes it.
    public private(set) var warnings: [Problem] = []
    /// The keys Nesos uses, in the order they were printed.
    public private(set) var keys: [String] = []
    /// The names of the SF Symbols, by place.
    public private(set) var icons: [(path: String, name: String)] = []

    /// The sites the images come from, by place.
    public private(set) var images: [(path: String, host: String)] = []

    public static func == (left: Self, right: Self) -> Bool {
        left.errors == right.errors && left.warnings == right.warnings && left.keys == right.keys
            && left.icons.map(\.name) == right.icons.map(\.name)
            && left.images.map(\.host) == right.images.map(\.host)
    }

    public init(_ data: Data) {
        do {
            guard !data.allSatisfy({ $0 <= 0x20 }) else { throw APIError("the script printed nothing") }
            let json: JSON
            do { json = try JSON(parsing: data) } catch { throw APIError(Self.explain(error, in: data)) }
            guard let members = json.members else { throw APIError("print one object, between { and }") }
            read(json, at: "", as: Self.widget)
            keys = members.filter { Self.widget[$0.key] != nil && $0.value != .null }.map(\.key)
        } catch {
            fail("", (error as? APIError)?.description ?? "not valid JSON")
        }
    }

    /// Checks something the format does not say, such as whether an icon exists.
    public mutating func warn(_ path: String, _ message: String) { warnings.append(Problem(path: path, message: message)) }
    private mutating func fail(_ path: String, _ message: String) { errors.append(Problem(path: path, message: message)) }

    // MARK: Format

    private indirect enum Kind: Sendable {
        case text(limit: Int?)
        case name, icon, color, date, link, image, flag
        case number(ClosedRange<Double>?)
        case numbers
        case object([String: Field])
        case list([String: Field], maximum: Int)
    }

    private struct Field: Sendable {
        let kind: Kind
        var isRequired = false
    }

    private static let row: [String: Field] = [
        "label": Field(kind: .text(limit: nil), isRequired: true), "value": Field(kind: .text(limit: nil)), "until": Field(kind: .date), "since": Field(kind: .date),
        "icon": Field(kind: .icon), "image": Field(kind: .image), "color": Field(kind: .color), "progress": Field(kind: .number(0...1)),
        "url": Field(kind: .link), "action": Field(kind: .name),
    ]
    private static let button: [String: Field] = [
        "title": Field(kind: .text(limit: nil), isRequired: true), "action": Field(kind: .name), "url": Field(kind: .link),
    ]
    private static let alert: [String: Field] = [
        "id": Field(kind: .name), "title": Field(kind: .text(limit: nil), isRequired: true), "text": Field(kind: .text(limit: nil)),
        "icon": Field(kind: .icon), "color": Field(kind: .color),
    ]
    private static let input: [String: Field] = [
        "action": Field(kind: .name, isRequired: true), "placeholder": Field(kind: .text(limit: nil)),
    ]
    private static let widget: [String: Field] = [
        "title": Field(kind: .text(limit: nil)), "icon": Field(kind: .icon), "image": Field(kind: .image), "color": Field(kind: .color),
        "value": Field(kind: .text(limit: nil)), "until": Field(kind: .date), "since": Field(kind: .date), "caption": Field(kind: .text(limit: nil)),
        "compact": Field(kind: .text(limit: 16)), "text": Field(kind: .text(limit: 4000)),
        "progress": Field(kind: .number(0...1)), "chart": Field(kind: .numbers), "input": Field(kind: .object(input)),
        "rows": Field(kind: .list(row, maximum: 20)), "buttons": Field(kind: .list(button, maximum: 3)),
        "alerts": Field(kind: .list(alert, maximum: 5)), "refresh": Field(kind: .number(5...86400)), "background": Field(kind: .flag),
    ]

    // MARK: Reading

    private mutating func read(_ object: JSON, at path: String, as fields: [String: Field]) {
        guard let members = object.members else { return fail(path, "must be an object, between { and }") }
        let prefix = path.isEmpty ? "" : path + "."
        for (index, member) in members.enumerated() {
            if members[..<index].contains(where: { $0.key == member.key }) { warn(prefix + member.key, "is there twice") }
            guard let field = fields[member.key] else {
                let close = fields.keys.sorted().first { Self.isClose($0, member.key) }
                warn(prefix + member.key, "unknown key, left out" + (close.map { ". Did you mean \($0)?" } ?? ""))
                continue
            }
            if member.value != .null { read(member.value, at: prefix + member.key, as: field.kind) }
        }
        for (key, field) in fields.sorted(by: { $0.key < $1.key }) where field.isRequired && (object[key] ?? .null) == .null {
            fail(prefix + key, "is required")
        }
    }

    private mutating func read(_ value: JSON, at path: String, as kind: Kind) {
        switch kind {
        case .text(let limit):
            switch value {
            case .string(let text):
                if let limit, text.count > limit { warn(path, "is cut after \(limit) characters") }
            case .number(let number): if !Self.isFinite(number) { fail(path, "this number is too large") }
            default: fail(path, "must be a text or a number")
            }
        case .name:
            if value.string == nil { fail(path, "must be a text, between quotes") }
        case .icon:
            guard let name = value.string else { return fail(path, "must be the name of an SF Symbol") }
            icons.append((path, name))
        case .color:
            if value.string.flatMap(APIColor.init) == nil {
                fail(path, "must be one of " + APIColor.allCases.map(\.rawValue).joined(separator: ", "))
            }
        case .flag:
            if value.bool == nil { fail(path, "must be true or false, without quotes") }
        case .link:
            guard let url = value.string.flatMap({ URL(string: $0) }), ["http", "https"].contains(url.scheme?.lowercased()), url.host() != nil else {
                return fail(path, "must be a link that starts with http:// or https://")
            }
        case .image:
            guard let url = value.string.flatMap({ URL(string: $0) }), url.scheme?.lowercased() == "https", let host = url.host()?.lowercased(),
                  !host.isEmpty, url.user() == nil, url.password() == nil, url.port == nil || url.port == 443 else {
                return fail(path, "must be the address of an image, that starts with https://")
            }
            images.append((path, host))
        case .date:
            if !Self.isDate(value) { fail(path, "must be the seconds since 1970, or a date such as 2027-01-31T18:00:00Z") }
        case .number(let range):
            guard case .number(let text) = value, let number = Double(text), number.isFinite else { return fail(path, "must be a number, without quotes") }
            if let range, !range.contains(number) {
                warn(path, "must be between \(range.lowerBound.formatted(.number.grouping(.never))) and \(range.upperBound.formatted(.number.grouping(.never)))")
            }
        case .numbers:
            guard let values = value.array else { return fail(path, "must be a list of numbers, between [ and ]") }
            for (index, value) in values.enumerated() {
                guard case .number(let number) = value, Self.isFinite(number) else { fail("\(path)[\(index)]", "must be a number"); continue }
            }
            if values.count == 1 { warn(path, "one number makes no line") }
        case .object(let fields): read(value, at: path, as: fields)
        case .list(let fields, let maximum):
            guard let values = value.array else { return fail(path, "must be a list, between [ and ]") }
            for (index, value) in values.enumerated() {
                read(value, at: "\(path)[\(index)]", as: fields)
                if path == "buttons", value["action"] ?? .null == .null, value["url"] ?? .null == .null {
                    warn("\(path)[\(index)]", "does nothing: give it an action or a url")
                }
            }
            if values.count > maximum { warn(path, "only the first \(maximum) of \(values.count) show") }
        }
    }

    private static func isFinite(_ number: String) -> Bool { Double(number)?.isFinite ?? false }

    private static func isDate(_ value: JSON) -> Bool {
        switch value {
        case .number(let text): return Double(text).map { (0...1e11).contains($0) } ?? false
        case .string(let text):
            return (try? Date(text, strategy: .iso8601)) != nil
                || (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) != nil
        default: return false
        }
    }

    /// One letter added, missing or changed, or another case.
    private static func isClose(_ known: String, _ typed: String) -> Bool {
        let a = Array(known), b = Array(typed.lowercased())
        guard abs(a.count - b.count) <= 1 else { return false }
        let start = zip(a, b).prefix { $0 == $1 }.count
        let end = zip(a.reversed(), b.reversed()).prefix { $0 == $1 }.count
        return start + end >= max(a.count, b.count) - 1
    }

    /// The line where the JSON breaks, which is what a script's author can find.
    private static func explain(_ error: any Error, in data: Data) -> String {
        let text = String(describing: error)
        guard let match = text.firstMatch(of: /near byte ([0-9]+)/), let byte = Int(match.1) else { return "not valid JSON" }
        let before = data.prefix(byte)
        let line = before.count { $0 == 0x0A } + 1
        let start = before.lastIndex(of: 0x0A).map { $0 + 1 } ?? 0
        let end = data[start...].firstIndex(of: 0x0A) ?? data.count
        let shown = String(decoding: data[start..<end], as: UTF8.self).trimmingCharacters(in: .whitespaces)
        return "not valid JSON, line \(line)" + (shown.isEmpty ? "" : ": \(shown.prefix(80))")
    }
}
