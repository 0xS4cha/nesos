import CoreGraphics
import NesosKit
import SwiftUI

public enum IslandLayout {
    public static let flare: CGFloat = 8
    public static let compactSlotWidth: CGFloat = 44
    /// Each side takes what its content needs, up to what the activity allows.
    nonisolated public static let slotWidths: ClosedRange<CGFloat> = 22...96
    public static let canvasMargin = CGSize(width: 110, height: CompanionFigure.size.height)
    /// What the island adds on its left for the companion.
    public static let companionWidth: CGFloat = 38
    public static let bubbleSize: CGFloat = 30
    public static let bubbleStopWidth: CGFloat = 32
    nonisolated public static let bubbleGap: CGFloat = 6
    /// The corners of the floating island when it is open.
    nonisolated static let floatingRadius: CGFloat = 36
    public static let peekLineHeight: CGFloat = 26
    public static let peekLineWidths: ClosedRange<CGFloat> = 120...400
    public static let peekLineMargin: CGFloat = 24

    /// What the peek shows: a line, or nothing but a slight swell of the closed island.
    public enum Peek: Hashable, Sendable {
        /// With the width of its text.
        case line(CGFloat)
        case swell(hasActivity: Bool)
    }

    public static func compactInset(_ geometry: NotchGeometry) -> CGFloat {
        geometry.isFloating ? 10 : flare + 8
    }

    public static func size(
        for mode: IslandMode, in geometry: NotchGeometry, slotWidth: CGFloat = compactSlotWidth, contentHeight: CGFloat? = nil, peek: Peek = .line(peekLineWidths.lowerBound),
        banner: CGSize? = nil
    ) -> CGSize {
        let slots = geometry.centerGap + 2 * (slotWidth + compactInset(geometry))
        let compactWidth = max(slots, banner.map { $0.width + 2 * flare } ?? 0)
        switch mode {
        case .idle:
            return geometry.isFloating
                ? .zero
                : CGSize(width: geometry.notchSize.width + 2 * flare, height: geometry.notchSize.height)
        case .compact:
            return CGSize(width: compactWidth, height: geometry.barHeight + (banner?.height ?? 0))
        case .peek:
            switch peek {
            case .line(let width):
                return CGSize(width: max(compactWidth, width + 2 * (peekLineMargin + flare)), height: geometry.barHeight + peekLineHeight)
            case .swell(let hasActivity):
                let closed = size(for: hasActivity ? .compact : .idle, in: geometry, slotWidth: slotWidth, banner: banner)
                return closed == .zero ? .zero : CGSize(width: closed.width + 10, height: closed.height + 5)
            }
        case .expanded:
            return CGSize(
                width: max(geometry.expandedContentSize.width, compactWidth),
                height: min(contentHeight ?? .infinity, geometry.expandedContentSize.height) + geometry.headerHeight
            )
        }
    }

    public static func bottomRadius(for mode: IslandMode, in geometry: NotchGeometry, hasBanner: Bool = false) -> CGFloat {
        if hasBanner, mode != .expanded { return 24 }
        return switch mode {
        case .idle: geometry.isFloating ? 0 : 8
        case .compact: geometry.isFloating ? geometry.barHeight / 2 : 12
        case .peek: geometry.isFloating ? 20 : 16
        case .expanded: geometry.isFloating ? floatingRadius : 32
        }
    }

    public static func frame(
        for mode: IslandMode, in geometry: NotchGeometry, slotWidth: CGFloat, peek: Peek = .line(peekLineWidths.lowerBound), banner: CGSize? = nil, screen: CGRect
    ) -> CGRect {
        let size = size(for: mode, in: geometry, slotWidth: slotWidth, peek: peek, banner: banner)
        return CGRect(
            x: screen.midX - size.width / 2,
            y: screen.maxY - geometry.topInset - size.height,
            width: size.width,
            height: size.height
        )
    }

    public static func bubbleFrame(
        in geometry: NotchGeometry, slotWidth: CGFloat, isOpen: Bool, banner: CGSize? = nil, screen: CGRect
    ) -> CGRect {
        let island = frame(for: .compact, in: geometry, slotWidth: slotWidth, banner: banner, screen: screen)
        return CGRect(
            x: island.maxX + bubbleGap,
            y: island.maxY - geometry.barHeight / 2 - bubbleSize / 2,
            width: bubbleSize + (isOpen ? bubbleStopWidth : 0),
            height: bubbleSize
        )
    }

    public static func canvasSize(in geometry: NotchGeometry) -> CGSize {
        let expanded = size(for: .expanded, in: geometry)
        return CGSize(
            width: max(expanded.width + canvasMargin.width, 720),
            height: expanded.height + geometry.topInset + canvasMargin.height
        )
    }
}

public enum IslandAnimation {
    public static let open = Animation.spring(response: 0.42, dampingFraction: 0.72)
    public static let close = Animation.spring(response: 0.48, dampingFraction: 0.8)
    /// A drop that comes off, or falls back: slower and looser than the rest.
    static let drop = Animation.spring(response: 0.6, dampingFraction: 0.7)
    static let release = Animation.spring(response: 0.34, dampingFraction: 0.62)
    static let peek = Animation.spring(response: 0.3, dampingFraction: 0.75)
    public static let content = Animation.spring(response: 0.38, dampingFraction: 0.82)

    /// With Reduce Motion, sizes change without a bounce.
    static func resize(to mode: IslandMode, reduced: Bool = false) -> Animation {
        if reduced { return .smooth(duration: 0.25) }
        return switch mode {
        case .expanded: open
        case .peek: peek
        case .idle, .compact: close
        }
    }
}
