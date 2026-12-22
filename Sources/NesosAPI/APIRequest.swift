import Foundation

nonisolated public enum APIColor: String, Codable, CaseIterable, Sendable {
    case white, red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple, pink
}

nonisolated public struct APIRequest: Codable, Equatable, Sendable {
    public enum Command: String, Codable, Sendable {
        case ping, notify, show, progress, finish, dismiss, clear, ask
    }

    public var command: Command
    public var id: String?
    public var title: String?
    public var body: String?
    public var icon: String?
    public var color: APIColor?
    public var value: Double?
    public var duration: Double?
    public var success: Bool?
    public var url: String?
    public var pid: Int32?

    public init(
        _ command: Command, id: String? = nil, title: String? = nil, body: String? = nil, icon: String? = nil,
        color: APIColor? = nil, value: Double? = nil, duration: Double? = nil, success: Bool? = nil,
        url: String? = nil, pid: Int32? = nil
    ) {
        self.command = command
        self.id = id
        self.title = title
        self.body = body
        self.icon = icon
        self.color = color
        self.value = value
        self.duration = duration
        self.success = success
        self.url = url
        self.pid = pid
    }

    public func validated() throws -> APIRequest {
        var request = self
        if command == .ask {
            // Never shorten what someone is about to approve.
            guard (title ?? "").count <= 120 else { throw APIError("The title of a question is limited to 120 characters.") }
            guard (body ?? "").count <= Self.maximumQuestion else { throw APIError("The question is too long to show in the island.") }
        } else {
            request.title = Self.trimmed(title, limit: 120)
            request.body = Self.trimmed(body, limit: 500)
        }
        if let id, id.isEmpty || id.count > 64 { throw APIError("The id must have 1 to 64 characters.") }
        switch command {
        case .ask where (title ?? "").allSatisfy(\.isWhitespace): throw APIError("ask needs a title.")
        case .notify where request.title == nil: throw APIError("notify needs a title.")
        case .show where id == nil || request.title == nil: throw APIError("show needs an id and a title.")
        case .progress where id == nil || value == nil: throw APIError("progress needs an id and a value.")
        case .finish where id == nil: throw APIError("done and fail need an id.")
        case .dismiss where id == nil: throw APIError("dismiss needs an id.")
        default: break
        }
        if let value {
            guard value.isFinite, (0...1).contains(value) else { throw APIError("The value must be between 0 and 1.") }
        }
        if let duration {
            guard duration.isFinite, (1...60).contains(duration) else { throw APIError("The duration must be between 1 and 60 seconds.") }
        }
        if let url {
            guard let link = URL(string: url), ["http", "https"].contains(link.scheme?.lowercased()), link.host() != nil else {
                throw APIError("The url must start with http:// or https://.")
            }
        }
        if let pid, pid <= 0 { throw APIError("The pid must be positive.") }
        return request
    }

    public static let maximumQuestion = 20_000

    private static func trimmed(_ text: String?, limit: Int) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text.count > limit ? String(text.prefix(limit - 1)) + "…" : text
    }
}

nonisolated public enum APIDecision: String, Codable, Sendable {
    case allow, deny
}

nonisolated public struct APIResponse: Codable, Equatable, Sendable {
    public var ok: Bool
    public var error: String?
    public var decision: APIDecision?

    public init(error: String? = nil, decision: APIDecision? = nil) {
        self.ok = error == nil
        self.error = error
        self.decision = decision
    }
}

nonisolated public struct APIError: Error, Equatable, CustomStringConvertible {
    public let description: String
    public init(_ description: String) { self.description = description }
}
