@testable import FeatureWidgets
import Foundation
@testable import NesosKit
@testable import NesosUI
import SwiftUI
import Testing

@MainActor
struct WidgetMotionTests {
    @Test func aRowKeepsItsNameWhenTheOrderChanges() throws {
        func ids(_ labels: [String]) throws -> [String] {
            let rows = labels.map { "{\"label\":\"\($0)\"}" }.joined(separator: ",")
            return WidgetContent.keyed(try WidgetContent.read(Data("{\"rows\":[\(rows)]}".utf8)).rows ?? []).map(\.id)
        }
        let before = try ids(["Bitcoin", "Solana"]), after = try ids(["Solana", "Bitcoin"])
        #expect(before == after.reversed())
        let twice = try ids(["A", "A", "B"])
        #expect(Set(twice).count == 3)
    }

    @Test func aLineBendsBetweenDifferentNumbersOfPoints() {
        #expect(Trend([0, 1]).resampled(to: 3) == [0, 0.5, 1])
        #expect(Trend([0.4]).resampled(to: 2) == [0.4, 0.4])
        #expect(Trend.zero.resampled(to: 2) == [0, 0])
        #expect((Trend([1, 1, 1]) - Trend([0, 1])).values == [1, 0.5, 0])
        #expect((Trend([0.2, 0.4]) + .zero).values == [0.2, 0.4])
    }

    @Test(arguments: [CGSize(width: 201, height: 33), CGSize(width: 560, height: 200), CGSize(width: 20, height: 6)])
    func theIslandStaysInItsFrame(size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        for radius in [0, 8, 32, 60] as [CGFloat] {
            let bounds = IslandShape(topRadius: 8, bottomRadius: radius, isFloating: false).path(in: rect).boundingRect
            #expect(rect.insetBy(dx: -0.01, dy: -0.01).contains(bounds))
            #expect(abs(bounds.height - size.height) < 0.01)
        }
    }

    @Test func whitesGetStrongerWithIncreaseContrast() {
        for white in InkLevel.allCases.map(\.white) + SurfaceLevel.allCases.map(\.white) {
            #expect(white.increased >= white.opacity)
        }
    }
}
