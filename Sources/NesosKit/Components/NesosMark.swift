import AppKit
import SwiftUI

/// The logo: the companion under the island, its eyes cut out. One shape, for one colour on another.
nonisolated public struct NesosMark: Shape {
    /// Where it is drawn, in the 1024 points of the app icon.
    public static let bounds = CGRect(x: 196, y: 246, width: 632, height: 522)

    public init() {}

    /// As large as fits, in the middle.
    public func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / Self.bounds.width, rect.height / Self.bounds.height)
        return Self.drawing.applying(
            CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: scale, y: scale)
                .translatedBy(x: -Self.bounds.midX, y: -Self.bounds.midY)
        )
    }

    private static var drawing: Path {
        var mark = Path(roundedRect: CGRect(x: 196, y: 246, width: 632, height: 136), cornerRadius: 68)
        // It stands to the side: right under the middle, the bar would look like its hat.
        let body = Path(ellipseIn: CGRect(x: 424, y: 416, width: 380, height: 352))
        let eyes = [540.0, 652].map { Path(roundedRect: CGRect(x: $0 - 33, y: 488, width: 66, height: 122), cornerRadius: 33) }
        mark.addPath(eyes.reduce(body) { $0.subtracting($1) })
        return mark
    }

    /// For the menu bar, which gives it its colour.
    public static func template(width: CGFloat) -> NSImage {
        let size = CGSize(width: width, height: (width * bounds.height / bounds.width).rounded(.up))
        let image = NSImage(size: size, flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(NesosMark().path(in: rect).cgPath)
            context.fillPath()
            return true
        }
        image.isTemplate = true
        return image
    }
}
