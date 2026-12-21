nonisolated public struct FeatureID: Hashable, Sendable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String

    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.init(value) }

    public var description: String { rawValue }
}

nonisolated public struct ActivityID: Hashable, Sendable, CustomStringConvertible {
    public let feature: FeatureID
    public let key: String

    public init(feature: FeatureID, key: String) {
        self.feature = feature
        self.key = key
    }

    public var description: String { "\(feature).\(key)" }
}
