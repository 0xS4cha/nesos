import AppKit
import NesosKit
import SwiftUI

/// The companion wherever the user wants it. `size` is that of the island.
struct CompanionView: View {
    let companion: Companion
    let size: CGSize
    let mode: IslandMode
    let geometry: NotchGeometry

    @AppStorage(CompanionSettings.place.key) private var place = CompanionSettings.place.defaultValue
    @AppStorage(CompanionSettings.side.key) private var side = CompanionSettings.side.defaultValue
    @AppStorage(CompanionSettings.name.key) private var name = CompanionSettings.name.defaultValue
    @AppStorage(CompanionSettings.showsName.key) private var showsName = CompanionSettings.showsName.defaultValue
    @AppStorage(CompanionSettings.followsActivity.key) private var followsActivity = CompanionSettings.followsActivity.defaultValue
    @AppStorage(CompanionSettings.color.key) private var color = CompanionSettings.color.defaultValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var paint: CompanionPaint {
        if followsActivity, let tint = companion.tint { return CompanionPaint(tint: tint) }
        return (CompanionColor(rawValue: color) ?? .violet).paint
    }

    private var isShown: Bool { Self.isShown(companion, mode: mode) }

    private static func isShown(_ companion: Companion, mode: IslandMode) -> Bool {
        companion.isOut && (mode != .expanded || companion.mood.staysWhenOpen)
    }

    /// How much the island grows for it on `side`: what stands beside the island moves by as much.
    static func room(for companion: Companion, mode: IslandMode, on side: CompanionSide) -> CGFloat {
        guard CompanionSettings.place.value == CompanionPlace.island.rawValue, CompanionSettings.side.value == side.rawValue,
              isShown(companion, mode: mode) else { return 0 }
        let name = CompanionSettings.name.value
        let greets = companion.mood == .hello && CompanionSettings.showsName.value && !name.isEmpty
        return IslandLayout.companionWidth + (greets ? width(of: name) : 0)
    }

    var body: some View {
        switch CompanionPlace(rawValue: place) ?? .island {
        case .island: room
        case .below: figure(onlyEyes: false)
        case .eyes: figure(onlyEyes: true)
        }
    }

    // MARK: Under the edge

    private func figure(onlyEyes: Bool) -> some View {
        // A floating island that is not there leaves the top of the screen.
        let edge = size == .zero ? -geometry.topInset : size.height
        return ZStack(alignment: .top) {
            if isShown {
                CompanionFigure(
                    mood: companion.mood, since: companion.since, isPetted: companion.isPetted,
                    paint: paint, name: name, showsName: showsName, onlyEyes: onlyEyes
                ) { [companion] in Self.gaze(from: companion.origin, x: 0, down: edge + CompanionFigure.drop) }
                    .transition(reduceMotion ? .opacity : .companion)
            }
        }
        .frame(width: CompanionFigure.size.width, height: CompanionFigure.size.height, alignment: .top)
        .animation(reduceMotion ? .smooth(duration: 0.25) : .spring(response: 0.62, dampingFraction: 0.68), value: isShown)
        .offset(y: edge - CompanionFigure.overlap)
        .allowsHitTesting(false)
    }

    // MARK: In the island

    /// The island grows on one side. This part is behind it, so that both make one black shape.
    private var room: some View {
        let stands = size == .zero
        // Over a line of peek or an open island, it keeps the height of the menu bar.
        let isTall = mode == .expanded || size.height > geometry.barHeight + 10
        let height = isTall || stands ? geometry.barHeight : size.height
        let greets = companion.mood == .hello && showsName && !name.isEmpty
        let width = isShown ? IslandLayout.companionWidth + (greets ? Self.width(of: name) : 0) : 0
        let tuck: CGFloat = stands ? 0 : geometry.isFloating ? geometry.barHeight : 40
        let shape = IslandShape(
            topRadius: geometry.isFloating ? 0 : IslandLayout.flare,
            bottomRadius: geometry.isFloating ? height / 2 : IslandLayout.bottomRadius(for: isTall ? .compact : mode, in: geometry),
            isFloating: geometry.isFloating
        )
        let inset = geometry.isFloating ? 0 : IslandLayout.flare
        let isRight = side == CompanionSide.right.rawValue
        let outward: CGFloat = isRight ? 1 : -1
        return shape.fill(.black)
            .overlay(alignment: isRight ? .trailing : .leading) {
                if isShown {
                    HStack(spacing: 0) {
                        CompanionInside(
                            mood: companion.mood, since: companion.since, isPetted: companion.isPetted, paint: paint, name: name,
                            height: height
                        ) { [companion, size] in
                            Self.gaze(from: companion.origin, x: outward * (size.width / 2 + width / 2 - inset), down: height / 2)
                        }
                        .frame(width: IslandLayout.companionWidth)
                        if greets {
                            Text(verbatim: name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .frame(width: Self.width(of: name) - 6, alignment: .leading)
                        }
                    }
                    .padding(isRight ? .trailing : .leading, inset)
                    // Comes from behind the notch.
                    .transition(reduceMotion ? .opacity : .offset(x: -outward * IslandLayout.companionWidth).combined(with: .opacity))
                }
            }
            .clipShape(shape)
            .frame(width: width + tuck, height: height)
            .opacity(stands && !isShown ? 0 : 1)
            .offset(x: stands ? 0 : outward * (size.width / 2 + width - (width + tuck) / 2))
            .animation(reduceMotion ? .smooth(duration: 0.25) : .spring(response: 0.5, dampingFraction: 0.72), value: width)
            .allowsHitTesting(false)
    }

    private static func width(of name: String) -> CGFloat {
        let text = (name as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)])
        return min(text.width.rounded(.up) + 12, 84)
    }

    /// Toward the pointer, from a point beside and under the middle of the top of the island.
    private static func gaze(from origin: CGPoint?, x: CGFloat, down: CGFloat) -> CGPoint? {
        guard let origin else { return nil }
        let pointer = NSEvent.mouseLocation
        let away = CGPoint(x: pointer.x - origin.x - x, y: origin.y - down - pointer.y)
        let distance = hypot(away.x, away.y)
        guard distance > 1 else { return .zero }
        let reach = min(distance / 60, 1)
        return CGPoint(x: away.x / distance * reach, y: away.y / distance * reach)
    }
}

/// The island gives a little when the companion leaves it or falls back in. It only ever grows: the notch is behind.
struct CompanionRecoil: ViewModifier {
    let companion: Companion

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : companion.kicks) { [strength = companion.kick] view, push in
            let push = max(push, 0)
            return view.scaleEffect(x: 1 + 0.03 * strength * push, y: 1 + 0.16 * strength * push, anchor: .top)
        } keyframes: { _ in
            CubicKeyframe(1, duration: 0.13)
            SpringKeyframe(0, duration: 0.5, spring: Spring(response: 0.26, dampingRatio: 0.5))
        }
    }
}
