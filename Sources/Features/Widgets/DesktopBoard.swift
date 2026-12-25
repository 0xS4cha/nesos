import CoreGraphics
import Foundation
import Observation

/// A widget on the desktop.
nonisolated struct DesktopPlace: Codable, Equatable, Identifiable, Sendable {
    enum Size: String, Codable, CaseIterable, Sendable {
        case small, medium, large

        /// Two small ones and their gap are as wide as a medium one, two medium ones as high as a large one.
        var points: CGSize {
            switch self {
            case .small: CGSize(width: 170, height: 170)
            case .medium: CGSize(width: 356, height: 170)
            case .large: CGSize(width: 356, height: 356)
            }
        }
    }

    /// The name of its script.
    let file: String
    var size: Size
    /// From the top left corner of what the menu bar and the Dock leave free.
    var x: Double
    var y: Double
    /// The display it was put on. When that one is unplugged, the widget waits on another.
    var screen: String

    var id: String { file }
    var frame: CGRect { CGRect(origin: CGPoint(x: x, y: y), size: size.points) }
}

/// Where the widgets of the desktop are. The first corner is at the top left.
@Observable
final class DesktopBoard {
    private(set) var places: [DesktopPlace]
    @ObservationIgnored var didChange: () -> Void = {}
    @ObservationIgnored private let save: ([DesktopPlace]) -> Void

    init(_ places: [DesktopPlace] = [], save: @escaping ([DesktopPlace]) -> Void = { _ in }) {
        self.places = places
        self.save = save
    }

    func place(of file: String) -> DesktopPlace? { places.first { $0.file == file } }

    func add(_ file: String, size: DesktopPlace.Size = .medium, screen: String, area: CGSize) {
        guard place(of: file) == nil else { return }
        let others = places.filter { $0.screen == screen }.map(\.frame)
        let origin = DesktopGrid.free(size.points, near: .zero, others: others, area: area)
        places.append(DesktopPlace(file: file, size: size, x: origin.x, y: origin.y, screen: screen))
        changed()
    }

    func move(_ file: String, to frame: CGRect, screen: String) {
        edit(file) {
            $0.x = frame.minX
            $0.y = frame.minY
            $0.screen = screen
        }
    }

    /// Grows where it is, or in the closest free place when another widget is in the way.
    func resize(_ file: String, to size: DesktopPlace.Size, area: CGSize?) {
        guard let place = place(of: file) else { return }
        let others = places.filter { $0.file != file && $0.screen == place.screen }.map(\.frame)
        edit(file) {
            $0.size = size
            guard let area else { return }
            let frame = DesktopGrid.settled($0.frame, others: others, area: area)
            $0.x = frame.minX
            $0.y = frame.minY
        }
    }

    /// From a file of settings: the widgets already there stay where they are.
    func restore(_ saved: [DesktopPlace]) {
        let new = saved.filter { place(of: $0.file) == nil && $0.x.isFinite && $0.y.isFinite }
        guard !new.isEmpty else { return }
        places += new
        changed()
    }

    func remove(_ file: String) {
        guard place(of: file) != nil else { return }
        places.removeAll { $0.file == file }
        changed()
    }

    private func edit(_ file: String, _ change: (inout DesktopPlace) -> Void) {
        guard let index = places.firstIndex(where: { $0.file == file }) else { return }
        let old = places[index]
        change(&places[index])
        if places[index] != old { changed() }
    }

    private func changed() {
        save(places)
        didChange()
    }
}

nonisolated enum DesktopGrid {
    static let gap: CGFloat = 16
    private static let pull: CGFloat = 14

    /// Sticks to the edges of the screen and of the other widgets when it is close to them.
    static func snapped(_ frame: CGRect, others: [CGRect], area: CGSize) -> CGRect {
        var frame = frame
        let columns = [gap, area.width - gap - frame.width] + others.flatMap { [$0.minX, $0.maxX - frame.width, $0.maxX + gap, $0.minX - gap - frame.width] }
        let rows = [gap, area.height - gap - frame.height] + others.flatMap { [$0.minY, $0.maxY - frame.height, $0.maxY + gap, $0.minY - gap - frame.height] }
        frame.origin.x = nearest(to: frame.minX, in: columns)
        frame.origin.y = nearest(to: frame.minY, in: rows)
        return clamped(frame, area: area)
    }

    /// Inside the screen, and beside the others rather than on them.
    static func settled(_ frame: CGRect, others: [CGRect], area: CGSize) -> CGRect {
        let frame = clamped(frame, area: area)
        guard others.contains(where: { $0.intersects(frame) }) else { return frame }
        return CGRect(origin: free(frame.size, near: frame.origin, others: others, area: area), size: frame.size)
    }

    static func clamped(_ frame: CGRect, area: CGSize) -> CGRect {
        CGRect(
            x: max(0, min(frame.minX, area.width - frame.width)), y: max(0, min(frame.minY, area.height - frame.height)),
            width: frame.width, height: frame.height
        )
    }

    /// The closest place that covers no other widget, column by column. On a full screen, they overlap.
    static func free(_ size: CGSize, near point: CGPoint, others: [CGRect], area: CGSize) -> CGPoint {
        let step = DesktopPlace.Size.small.points.width + gap
        let columns = stride(from: gap, through: max(gap, area.width - gap - size.width), by: step)
        let rows = stride(from: gap, through: max(gap, area.height - gap - size.height), by: step)
        let spots = columns.flatMap { x in rows.map { CGPoint(x: x, y: $0) } }
        let open = spots.filter { spot in
            !others.contains { $0.insetBy(dx: 1 - gap, dy: 1 - gap).intersects(CGRect(origin: spot, size: size)) }
        }
        return open.enumerated().min { a, b in
            let (first, second) = (distance(a.element, point), distance(b.element, point))
            return first == second ? a.offset < b.offset : first < second
        }?.element ?? clamped(CGRect(origin: CGPoint(x: max(gap, point.x), y: max(gap, point.y)), size: size), area: area).origin
    }

    private static func nearest(to value: CGFloat, in lines: [CGFloat]) -> CGFloat {
        guard let line = lines.min(by: { abs($0 - value) < abs($1 - value) }), abs(line - value) <= pull else { return value }
        return line
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
}
