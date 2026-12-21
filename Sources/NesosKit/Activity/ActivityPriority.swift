nonisolated public struct ActivityPriority: Comparable, Hashable, Sendable {
    public let rawValue: Int

    public init(_ rawValue: Int) { self.rawValue = rawValue }

    public static let low = Self(0)
    public static let normal = Self(100)
    public static let high = Self(200)
    public static let critical = Self(300)

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

nonisolated public enum ActivityLifetime: Hashable, Sendable {
    case persistent
    case transient(Duration)
}
