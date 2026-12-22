/// The order and visibility chosen in Settings › Pages.
nonisolated public struct PageArrangement: Equatable, Sendable {
    public var order: [FeatureID]
    public private(set) var hidden: Set<FeatureID>
    public private(set) var shown: Set<FeatureID>

    /// The page of blocks. It comes first until it is moved, and is off until it is turned on.
    public static let home: FeatureID = "home"

    public init(order: String, hidden: String, shown: String) {
        self.order = Self.ids(order)
        self.hidden = Set(Self.ids(hidden))
        self.shown = Set(Self.ids(shown))
        if !self.order.contains(Self.home) { self.order.insert(Self.home, at: 0) }
    }

    public func isVisible(_ id: FeatureID) -> Bool {
        !hidden.contains(id) && (id != Self.home || shown.contains(id))
    }

    public mutating func setVisible(_ id: FeatureID, _ isVisible: Bool) {
        if id == Self.home {
            hidden.remove(id)
            if isVisible { shown.insert(id) } else { shown.remove(id) }
        } else if isVisible {
            hidden.remove(id)
        } else {
            hidden.insert(id)
        }
    }

    /// Pages never moved keep their usual place, after the others.
    public func sorted(_ pages: [FeatureID]) -> [FeatureID] {
        let known = order.filter(pages.contains)
        return known + pages.filter { !known.contains($0) }
    }

    public func visible(_ pages: [FeatureID]) -> [FeatureID] {
        sorted(pages).filter(isVisible)
    }

    public static func text(_ ids: some Sequence<FeatureID>) -> String {
        ids.map(\.rawValue).joined(separator: "\n")
    }

    public static func text(_ ids: Set<FeatureID>) -> String {
        text(ids.sorted { $0.rawValue < $1.rawValue })
    }

    private static func ids(_ text: String) -> [FeatureID] {
        text.split(separator: "\n").map { FeatureID(String($0)) }
    }
}
