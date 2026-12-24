import SwiftUI

/// The whites of the island. They get stronger with Increase Contrast.
nonisolated public struct IslandWhite: ShapeStyle {
    let opacity: Double
    let increased: Double

    public func resolve(in environment: EnvironmentValues) -> Color {
        .white.opacity(environment.colorSchemeContrast == .increased ? increased : opacity)
    }
}

nonisolated public enum InkLevel: CaseIterable, Sendable {
    case full
    /// Text to read, a little under a title.
    case strong
    /// What goes with a title or a value.
    case soft
    /// Dates, hints, what is off.
    case quiet
    /// Placeholders and small signs that can be missed.
    case faint

    var white: IslandWhite {
        switch self {
        case .full: IslandWhite(opacity: 1, increased: 1)
        case .strong: IslandWhite(opacity: 0.88, increased: 1)
        case .soft: IslandWhite(opacity: 0.62, increased: 0.88)
        case .quiet: IslandWhite(opacity: 0.5, increased: 0.8)
        case .faint: IslandWhite(opacity: 0.35, increased: 0.7)
        }
    }
}

nonisolated public enum SurfaceLevel: CaseIterable, Sendable {
    /// Cards, tiles and rows.
    case card
    /// Buttons and fields, on the island or on a card.
    case control
    /// Under the pointer, dragged, or the empty part of a gauge.
    case raised

    var white: IslandWhite {
        switch self {
        case .card: IslandWhite(opacity: 0.07, increased: 0.16)
        case .control: IslandWhite(opacity: 0.13, increased: 0.26)
        case .raised: IslandWhite(opacity: 0.2, increased: 0.36)
        }
    }
}

nonisolated public extension ShapeStyle where Self == IslandWhite {
    static func ink(_ level: InkLevel) -> IslandWhite { level.white }
    static func surface(_ level: SurfaceLevel) -> IslandWhite { level.white }
}

/// The corners of what the island holds, always continuous.
nonisolated public enum Corner {
    /// Thumbnails.
    public static let thumbnail: CGFloat = 5
    /// Rows, fields and small images.
    public static let row: CGFloat = 10
    /// Cards, tiles and the icon of a card.
    public static let card: CGFloat = 14
    /// What fills the page: drop zones, the mirror.
    public static let panel: CGFloat = 20
}
