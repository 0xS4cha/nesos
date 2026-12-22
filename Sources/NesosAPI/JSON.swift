import Foundation

/// JSON that keeps the order of its keys and the spelling of its numbers,
/// so a file can be edited without rearranging it.
nonisolated public enum JSON: Equatable, Sendable {
    public struct Member: Equatable, Sendable {
        public var key: String
        public var value: JSON

        public init(_ key: String, _ value: JSON) {
            self.key = key
            self.value = value
        }
    }

    case object([Member])
    case array([JSON])
    case string(String)
    case number(String)
    case bool(Bool)
    case null

    public init(parsing data: Data) throws {
        var parser = Parser(bytes: [UInt8](data))
        self = try parser.document()
    }

    public subscript(key: String) -> JSON? {
        get {
            guard case .object(let members) = self else { return nil }
            return members.last { $0.key == key }?.value
        }
        set {
            guard case .object(var members) = self else { return }
            if let index = members.lastIndex(where: { $0.key == key }) {
                if let newValue { members[index].value = newValue } else { members.removeAll { $0.key == key } }
            } else if let newValue {
                members.append(Member(key, newValue))
            }
            self = .object(members)
        }
    }

    public var string: String? { if case .string(let value) = self { value } else { nil } }
    public var bool: Bool? { if case .bool(let value) = self { value } else { nil } }
    public var array: [JSON]? { if case .array(let value) = self { value } else { nil } }
    public var members: [Member]? { if case .object(let value) = self { value } else { nil } }
    public var integer: Int? { if case .number(let value) = self { Int(value) } else { nil } }

    public func text(pretty: Bool = false) -> String {
        var result = ""
        write(to: &result, indent: pretty ? 0 : nil)
        return result
    }

    public func data(pretty: Bool = false) -> Data { Data(text(pretty: pretty).utf8) }

    private func write(to result: inout String, indent: Int?) {
        switch self {
        case .null: result += "null"
        case .bool(let value): result += value ? "true" : "false"
        case .number(let value): result += value
        case .string(let value): Self.quote(value, to: &result)
        case .array(let values):
            Self.list(values, "[", "]", to: &result, indent: indent) { $0.write(to: &$1, indent: $2) }
        case .object(let members):
            Self.list(members, "{", "}", to: &result, indent: indent) { member, result, indent in
                Self.quote(member.key, to: &result)
                result += indent == nil ? ":" : ": "
                member.value.write(to: &result, indent: indent)
            }
        }
    }

    private static func list<Item>(
        _ items: [Item], _ open: String, _ close: String, to result: inout String, indent: Int?,
        _ write: (Item, inout String, Int?) -> Void
    ) {
        result += open
        let inner = indent.map { $0 + 1 }
        for (index, item) in items.enumerated() {
            if index > 0 { result += "," }
            if let inner { result += "\n" + String(repeating: "  ", count: inner) }
            write(item, &result, inner)
        }
        if let indent, !items.isEmpty { result += "\n" + String(repeating: "  ", count: indent) }
        result += close
    }

    private static func quote(_ text: String, to result: inout String) {
        result += "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": result += "\\\""
            case "\\": result += "\\\\"
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            case _ where scalar.value < 0x20: result += "\\u" + String(format: "%04x", scalar.value)
            default: result.unicodeScalars.append(scalar)
            }
        }
        result += "\""
    }

    private struct Parser {
        let bytes: [UInt8]
        var index = 0
        var depth = 0

        mutating func document() throws -> JSON {
            let result = try value()
            skipSpaces()
            guard index == bytes.count else { throw failure }
            return result
        }

        private var failure: APIError { APIError("Not valid JSON, near byte \(index).") }
        private var current: UInt8? { index < bytes.count ? bytes[index] : nil }

        private mutating func skipSpaces() {
            while let byte = current, [0x20, 0x09, 0x0A, 0x0D].contains(byte) { index += 1 }
        }

        private mutating func take(_ byte: Character) -> Bool {
            skipSpaces()
            guard current == byte.asciiValue else { return false }
            index += 1
            return true
        }

        private mutating func value() throws -> JSON {
            skipSpaces()
            depth += 1
            defer { depth -= 1 }
            guard depth < 200, let byte = current else { throw failure }
            switch byte {
            case UInt8(ascii: "{"):
                index += 1
                var members: [Member] = []
                if take("}") { return .object(members) }
                repeat {
                    skipSpaces()
                    let key = try string()
                    guard take(":") else { throw failure }
                    members.append(Member(key, try value()))
                } while take(",")
                guard take("}") else { throw failure }
                return .object(members)
            case UInt8(ascii: "["):
                index += 1
                var values: [JSON] = []
                if take("]") { return .array(values) }
                repeat { values.append(try value()) } while take(",")
                guard take("]") else { throw failure }
                return .array(values)
            case UInt8(ascii: "\""):
                return .string(try string())
            default:
                let start = index
                while let byte = current, !" \t\r\n,]}:".utf8.contains(byte) { index += 1 }
                let word = String(decoding: bytes[start..<index], as: UTF8.self)
                switch word {
                case "true": return .bool(true)
                case "false": return .bool(false)
                case "null": return .null
                default:
                    guard word.wholeMatch(of: /-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?/) != nil else { throw failure }
                    return .number(word)
                }
            }
        }

        private mutating func string() throws -> String {
            guard current == UInt8(ascii: "\"") else { throw failure }
            let start = index
            index += 1
            while let byte = current, byte != UInt8(ascii: "\"") {
                index += byte == UInt8(ascii: "\\") ? 2 : 1
            }
            guard current != nil else { throw failure }
            index += 1
            guard let text = try? JSONDecoder().decode(String.self, from: Data(bytes[start..<index])) else { throw failure }
            return text
        }
    }
}
