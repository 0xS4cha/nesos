import SwiftUI

nonisolated struct IslandShape: InsettableShape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat
    var isFloating: Bool
    var insetAmount: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { (topRadius, bottomRadius) = (newValue.first, newValue.second) }
    }

    func inset(by amount: CGFloat) -> IslandShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }

    func path(in rect: CGRect) -> Path {
        let inset = insetAmount
        let bottomRadius = max(bottomRadius - inset, 0)
        let rect = isFloating
            ? rect.insetBy(dx: inset, dy: inset)
            : CGRect(x: rect.minX + inset, y: rect.minY, width: rect.width - 2 * inset, height: rect.height - inset)
        guard rect.width > 0, rect.height > 0 else { return Path() }

        if isFloating {
            let radius = min(bottomRadius, rect.height / 2, rect.width / 2)
            return Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        }
        let top = min(topRadius, rect.width / 4)
        let left = rect.minX + top, right = rect.maxX - top
        // A continuous corner starts further than its radius: it shrinks where the sides are too short.
        let bottom = min(bottomRadius, (rect.height - min(top, rect.height)) / Self.reach, (right - left) / 2 / Self.reach)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: left, y: rect.minY + top), control: CGPoint(x: left, y: rect.minY))
        Self.addCorner(to: &path, at: CGPoint(x: left, y: rect.maxY), radius: bottom, from: CGVector(dx: 0, dy: -1), to: CGVector(dx: 1, dy: 0))
        Self.addCorner(to: &path, at: CGPoint(x: right, y: rect.maxY), radius: bottom, from: CGVector(dx: -1, dy: 0), to: CGVector(dx: 0, dy: -1))
        path.addLine(to: CGPoint(x: right, y: rect.minY + top))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: right, y: rect.minY))
        path.closeSubpath()
        return path
    }

    /// How far from the corner the curve starts, for a radius of 1.
    static let reach: CGFloat = 1.52866

    /// The corner of `RoundedCornerStyle.continuous`, as the screen and the windows of macOS have it.
    private static func addCorner(to path: inout Path, at corner: CGPoint, radius: CGFloat, from: CGVector, to: CGVector) {
        func point(_ along: CGFloat, _ after: CGFloat) -> CGPoint {
            CGPoint(x: corner.x + (from.dx * along + to.dx * after) * radius, y: corner.y + (from.dy * along + to.dy * after) * radius)
        }
        path.addLine(to: point(reach, 0))
        path.addCurve(to: point(0.63149, 0.07491), control1: point(1.08849, 0), control2: point(0.86841, 0))
        path.addCurve(to: point(0.07491, 0.63149), control1: point(0.37282, 0.16906), control2: point(0.16906, 0.37282))
        path.addCurve(to: point(0, reach), control1: point(0, 0.86841), control2: point(0, 1.08849))
    }
}
