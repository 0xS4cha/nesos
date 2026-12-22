import NesosKit
import SwiftUI

extension IslandController {
    /// The width of each side of the notch.
    var slotWidth: CGFloat {
        guard let current else { return IslandLayout.compactSlotWidth }
        return slotWidths[current.id] ?? IslandLayout.compactSlotWidth
    }

    var peekShape: IslandLayout.Peek {
        guard let current else { return .swell(hasActivity: false) }
        return current.activity.peek == nil
            ? .swell(hasActivity: true) : .line(lineWidths[current.id] ?? IslandLayout.peekLineWidths.lowerBound)
    }
}

/// The two sides of the notch: as wide as the larger of the two needs, and equal, so that the notch stays in the middle.
struct SlotLayout: Layout {
    let gap: CGFloat
    let maximum: CGFloat

    private func slot(_ subviews: Subviews) -> CGFloat {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width.rounded(.up) }.max() ?? 0
        return min(max(ideal, IslandLayout.slotWidths.lowerBound), max(maximum, IslandLayout.slotWidths.lowerBound))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: gap + 2 * slot(subviews), height: proposal.height ?? 32)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let slot = ProposedViewSize(width: slot(subviews), height: bounds.height)
        if let leading = subviews.first { leading.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: slot) }
        if subviews.count > 1 { subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: slot) }
    }
}

/// One view at its ideal width, within bounds.
struct CappedLayout: Layout {
    let widths: ClosedRange<CGFloat>

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: min(max(ideal.width.rounded(.up), widths.lowerBound), widths.upperBound), height: ideal.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: ProposedViewSize(bounds.size))
    }
}
