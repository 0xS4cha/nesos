import SwiftUI

/// A block a feature offers for the home page of the island.
public struct HomeTile: Identifiable {
    nonisolated public enum Size: String, CaseIterable, Sendable {
        case small
        /// Twice as wide.
        case wide
        /// The whole width of the page.
        case full

        public var columns: Int {
            switch self {
            case .small: 1
            case .wide: 2
            case .full: HomeBoard.columns
            }
        }

        var next: Size {
            switch self {
            case .small: .wide
            case .wide: .full
            case .full: .small
            }
        }
    }

    /// Kept in the user's settings: do not change it once released.
    public let id: String
    public let title: String
    public let systemImage: String
    public let view: (Size) -> AnyView

    public init(id: String, title: String, systemImage: String, @ViewBuilder view: @escaping (Size) -> some View) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.view = { AnyView(view($0)) }
    }
}

/// The blocks chosen for the home page, in order. Each takes the first free place it fits in.
nonisolated public struct HomeBoard: Equatable, Sendable {
    public struct Item: Identifiable, Equatable, Sendable {
        public let id: String
        public var size: HomeTile.Size

        public init(id: String, size: HomeTile.Size) {
            self.id = id
            self.size = size
        }
    }

    public struct Place: Identifiable, Equatable, Sendable {
        public let item: Item
        public let column: Int
        public let row: Int
        public var id: String { item.id }
    }

    public static let columns = 4
    public static let rows = 2

    public private(set) var items: [Item]

    /// One block a line: its size, a space, its id.
    public init(_ text: String) {
        var seen = Set<String>()
        items = text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let size = HomeTile.Size(rawValue: String(parts[0])), seen.insert(String(parts[1])).inserted else { return nil }
            return Item(id: String(parts[1]), size: size)
        }
    }

    public var text: String { items.map { "\($0.size.rawValue) \($0.id)" }.joined(separator: "\n") }

    /// Where the available blocks go. Those that do not fit are left out.
    public func places(available: Set<String>) -> [Place] {
        var isTaken = Array(repeating: Array(repeating: false, count: Self.columns), count: Self.rows)
        return items.filter { available.contains($0.id) }.compactMap { item in
            for row in 0..<Self.rows {
                for column in 0...(Self.columns - item.size.columns) {
                    let cells = column..<(column + item.size.columns)
                    guard cells.allSatisfy({ !isTaken[row][$0] }) else { continue }
                    cells.forEach { isTaken[row][$0] = true }
                    return Place(item: item, column: column, row: row)
                }
            }
            return nil
        }
    }

    /// The rows in use: an empty one takes no space in the island.
    public func rowCount(available: Set<String>) -> Int {
        (places(available: available).map(\.row).max() ?? -1) + 1
    }

    /// Before a change by hand: what does not fit must not pop up in the place just freed.
    /// Blocks of features that are off stay, for when they come back.
    private func pruned(available: Set<String>) -> HomeBoard {
        let shown = Set(places(available: available).map(\.id))
        var copy = self
        copy.items.removeAll { available.contains($0.id) && !shown.contains($0.id) }
        return copy
    }

    public func removing(_ id: String, available: Set<String>) -> HomeBoard {
        var copy = pruned(available: available)
        copy.items.removeAll { $0.id == id }
        return copy
    }

    /// Adds a block as wide as it can be without starting a new row, or on a row of its own.
    /// When the page is full, the others shrink from the end. Nil when even that leaves no room.
    public func adding(_ id: String, available: Set<String>) -> HomeBoard? {
        var copy = pruned(available: available)
        guard !copy.items.contains(where: { $0.id == id }) else { return nil }
        while true {
            let rows = copy.rowCount(available: available)
            let fitting = HomeTile.Size.allCases.reversed().map { size in
                var next = copy
                next.items.append(Item(id: id, size: size))
                return next
            }.filter { $0.places(available: available).contains { $0.id == id } }
            if let next = fitting.first(where: { $0.rowCount(available: available) == rows }) ?? fitting.first { return next }
            let shown = Set(copy.places(available: available).map(\.id))
            guard let index = copy.items.lastIndex(where: { $0.size != .small && shown.contains($0.id) }) else { return nil }
            copy.items[index].size = copy.items[index].size == .full ? .wide : .small
        }
    }

    /// The next size that leaves room for the others. Nil when there is none.
    public func resizing(_ id: String, available: Set<String>) -> HomeBoard? {
        var copy = pruned(available: available)
        guard let index = copy.items.firstIndex(where: { $0.id == id }) else { return nil }
        let count = copy.places(available: available).count
        let size = copy.items[index].size
        while true {
            copy.items[index].size = copy.items[index].size.next
            if copy.items[index].size == size { return nil }
            if copy.places(available: available).count == count { return copy }
        }
    }

    /// Puts a block where another one stands. Nil when that order would push one out.
    public func moving(_ id: String, to target: String, available: Set<String>) -> HomeBoard? {
        var copy = pruned(available: available)
        guard id != target, let from = copy.items.firstIndex(where: { $0.id == id }),
              let to = copy.items.firstIndex(where: { $0.id == target }) else { return nil }
        let count = copy.places(available: available).count
        let item = copy.items.remove(at: from)
        copy.items.insert(item, at: to)
        return copy.places(available: available).count == count ? copy : nil
    }
}
