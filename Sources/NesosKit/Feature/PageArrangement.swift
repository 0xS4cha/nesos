/// The order and visibility chosen in Settings › Pages.
nonisolated public struct PageArrangement: Equatable, Sendable {
    public var order: [FeatureID]
    public var hidden: Set<FeatureID>

    public init(order: String, hidden: String) {
        self.order = Self.ids(order)
        self.hidden = Set(Self.ids(hidden))
    }

    /// Pages never moved keep their usual place, after the others.
    public func sorted(_ pages: [FeatureID]) -> [FeatureID] {
        let known = order.filter(pages.contains)
        return known + pages.filter { !known.contains($0) }
    }

    public func visible(_ pages: [FeatureID]) -> [FeatureID] {
        sorted(pages).filter { !hidden.contains($0) }
    }

    public static func text(_ ids: some Sequence<FeatureID>) -> String {
        ids.map(\.rawValue).joined(separator: "\n")
    }

    private static func ids(_ text: String) -> [FeatureID] {
        text.split(separator: "\n").map { FeatureID(String($0)) }
    }
}
