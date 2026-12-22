import NesosKit
import SwiftUI

@MainActor
@Observable
final class IslandEffects {
    private(set) var waves = 0
    private(set) var shakes = 0
    private(set) var tint = Color.white

    func play(_ effect: IslandEffect, tint: Color) {
        self.tint = tint
        switch effect {
        case .wave: waves += 1
        case .shake: shakes += 1
        }
    }
}

/// The black body around the content. Follows the fingers without drawing the content again.
struct IslandBody: ViewModifier {
    let pull: IslandPull
    let mode: IslandMode
    let size: CGSize
    let geometry: NotchGeometry
    let isGlass: Bool
    var hasBanner = false
    let accent: Color?
    let effects: IslandEffects

    func body(content: Content) -> some View {
        let stretch = IslandStretch(distance: pull.distance, mode: mode, size: size, geometry: geometry)
        let shape = IslandShape(
            topRadius: geometry.isFloating ? 0 : IslandLayout.flare,
            bottomRadius: IslandLayout.bottomRadius(for: mode, in: geometry, hasBanner: hasBanner) + stretch.extraRadius,
            isFloating: geometry.isFloating
        )
        content
            .opacity(stretch.contentOpacity)
            .frame(width: stretch.size.width, height: stretch.size.height, alignment: .top)
            .background {
                if isGlass {
                    Color.clear.islandGlass(in: shape)
                        .overlay(alignment: .top) {
                            if !geometry.isFloating {
                                LinearGradient(
                                    stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.45), .init(color: .clear, location: 1)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                .frame(height: geometry.headerHeight + 30)
                            }
                        }
                        .clipShape(shape)
                } else {
                    shape.fill(.black)
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder((accent ?? .clear).opacity(0.6), lineWidth: 1.5).mask { BelowTopEdge(isFloating: geometry.isFloating) } }
            .keyframeAnimator(initialValue: 0.0, trigger: effects.waves) { [tint = effects.tint, geometry] view, progress in
                view.overlay {
                    if progress > 0, progress < 1 { WaveGlow(shape: shape, tint: tint, progress: progress).mask { BelowTopEdge(isFloating: geometry.isFloating) } }
                }
            } keyframes: { _ in
                MoveKeyframe(0)
                CubicKeyframe(1, duration: 1.1)
            }
            .keyframeAnimator(initialValue: 0.0, trigger: effects.shakes) { view, x in
                view.offset(x: x)
            } keyframes: { _ in
                CubicKeyframe(-7, duration: 0.07)
                CubicKeyframe(6, duration: 0.09)
                CubicKeyframe(-4, duration: 0.09)
                CubicKeyframe(2, duration: 0.09)
                CubicKeyframe(0, duration: 0.1)
            }
            .contentShape(shape)
    }
}

/// The top edge is against the screen's.
private struct BelowTopEdge: View {
    let isFloating: Bool

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: isFloating ? 0 : 2)
            Color.black
        }
    }
}

/// Two lights leave the middle of the bottom edge and fade at the sides.
private struct WaveGlow: View {
    let shape: IslandShape
    let tint: Color
    let progress: Double

    var body: some View {
        ZStack {
            shape.strokeBorder(tint, lineWidth: 5).blur(radius: 4)
            shape.strokeBorder(tint, lineWidth: 2)
        }
        .mask {
            ZStack {
                light(at: 0.5 - progress * 0.62)
                light(at: 0.5 + progress * 0.62)
            }
        }
        .opacity(min((1 - progress) * 2.5, 1))
        .clipShape(shape)
    }

    private func light(at centre: Double) -> some View {
        LinearGradient(
            colors: [.clear, .black, .clear],
            startPoint: UnitPoint(x: centre - 0.16, y: 0.5), endPoint: UnitPoint(x: centre + 0.16, y: 0.5)
        )
    }
}

/// The size of the island under the fingers.
struct IslandStretch: Equatable {
    let size: CGSize
    let contentOpacity: Double
    let extraRadius: CGFloat

    init(distance: CGFloat, mode: IslandMode, size: CGSize, geometry: NotchGeometry) {
        guard distance != 0, size != .zero else {
            self.size = size
            contentOpacity = 1
            extraRadius = 0
            return
        }
        let amount = Double(min(abs(distance) / IslandSwipe.threshold, 1))
        var result = size
        switch (mode, distance < 0) {
        case (.expanded, true):
            result.height -= IslandSwipe.resistance(distance, limit: 80)
            result.width -= IslandSwipe.resistance(distance, limit: 36)
            contentOpacity = 1 - 0.35 * amount
            extraRadius = 0
        case (.expanded, false):
            result.height += IslandSwipe.resistance(distance, limit: 16)
            contentOpacity = 1
            extraRadius = 0
        case (.idle, true):
            contentOpacity = 1
            extraRadius = 0
        case (.compact, true), (.peek, true):
            // The sides slip back behind the notch.
            let rest = geometry.isFloating ? size.width * 0.5 : geometry.notchSize.width + 2 * IslandLayout.flare
            result.width -= (size.width - rest) * 0.75 * amount
            contentOpacity = 1 - 0.85 * amount
            extraRadius = 0
        case (_, false):
            result.height += IslandSwipe.resistance(distance, limit: 44)
            result.width += IslandSwipe.resistance(distance, limit: 22)
            contentOpacity = 1
            extraRadius = IslandSwipe.resistance(distance, limit: 12)
        }
        self.size = result
    }
}
