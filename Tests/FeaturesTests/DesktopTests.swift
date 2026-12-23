import CoreGraphics
@testable import FeatureWidgets
import Foundation
import Testing

@MainActor
struct DesktopTests {
    private let area = CGSize(width: 1470, height: 860)

    @Test func newWidgetsNeverOverlap() {
        let board = DesktopBoard()
        for number in 0..<8 { board.add("\(number).sh", size: DesktopPlace.Size.allCases[number % 3], screen: "a", area: area) }
        for (index, place) in board.places.enumerated() {
            #expect(CGRect(origin: .zero, size: area).contains(place.frame))
            for other in board.places.dropFirst(index + 1) { #expect(!place.frame.intersects(other.frame)) }
        }
        #expect(board.places[0].frame.origin == CGPoint(x: 16, y: 16))
    }

    @Test func aWidgetIsThereOnce() {
        let board = DesktopBoard()
        board.add("a.sh", screen: "a", area: area)
        board.add("a.sh", screen: "b", area: area)
        #expect(board.places.count == 1)
    }

    @Test func sticksToEdgesAndNeighbours() {
        let size = DesktopPlace.Size.small.points
        let corner = DesktopGrid.snapped(CGRect(origin: CGPoint(x: 9, y: 25), size: size), others: [], area: area)
        #expect(corner.origin == CGPoint(x: 16, y: 16))
        let beside = DesktopGrid.snapped(CGRect(origin: CGPoint(x: 195, y: 10), size: size), others: [corner], area: area)
        #expect(beside.origin == CGPoint(x: 202, y: 16))
        let alone = DesktopGrid.snapped(CGRect(origin: CGPoint(x: 600, y: 400), size: size), others: [corner], area: area)
        #expect(alone.origin == CGPoint(x: 600, y: 400))
    }

    @Test func staysOnTheScreen() {
        let size = DesktopPlace.Size.large.points
        let frame = DesktopGrid.clamped(CGRect(origin: CGPoint(x: 5000, y: -300), size: size), area: area)
        #expect(CGRect(origin: .zero, size: area).contains(frame))
        // A screen smaller than the widget still shows its top left corner.
        #expect(DesktopGrid.clamped(frame, area: CGSize(width: 100, height: 100)).origin == .zero)
        #expect(DesktopGrid.free(size, near: .zero, others: [], area: .zero) == CGPoint(x: 16, y: 16))
    }

    @Test func growsBesideItsNeighbour() throws {
        let board = DesktopBoard()
        board.add("a.sh", size: .small, screen: "a", area: area)
        board.add("b.sh", size: .small, screen: "a", area: area)
        board.resize("a.sh", to: .large, area: area)
        let (first, second) = (try #require(board.place(of: "a.sh")), try #require(board.place(of: "b.sh")))
        #expect(first.size == .large)
        #expect(!first.frame.intersects(second.frame))
    }

    @Test func savesOnlyWhatChanges() throws {
        var saved: [[DesktopPlace]] = []
        let board = DesktopBoard { saved.append($0) }
        board.add("a.sh", screen: "a", area: area)
        let place = try #require(board.place(of: "a.sh"))
        board.move("a.sh", to: place.frame, screen: "a")
        #expect(saved.count == 1)
        board.move("a.sh", to: place.frame.offsetBy(dx: 50, dy: 0), screen: "b")
        board.remove("missing.sh")
        #expect(saved.count == 2)
        let data = try JSONEncoder().encode(board.places)
        #expect(try JSONDecoder().decode([DesktopPlace].self, from: data) == board.places)
    }
}
