import AppKit
import NesosKit
import SwiftUI

/// Lets the companion out under the lower edge of the island, `edge` points under its top.
struct CompanionView: View {
    let companion: Companion
    let edge: CGFloat
    let isOpen: Bool

    @AppStorage(CompanionSettings.name.key) private var name = CompanionSettings.name.defaultValue
    @AppStorage(CompanionSettings.showsName.key) private var showsName = CompanionSettings.showsName.defaultValue
    @AppStorage(CompanionSettings.followsActivity.key) private var followsActivity = CompanionSettings.followsActivity.defaultValue
    @AppStorage(CompanionSettings.color.key) private var color = CompanionSettings.color.defaultValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var paint: CompanionPaint {
        if followsActivity, let tint = companion.tint { return CompanionPaint(tint: tint) }
        return (CompanionColor(rawValue: color) ?? .violet).paint
    }

    var body: some View {
        let isShown = companion.isOut && (!isOpen || companion.mood.staysWhenOpen)
        ZStack(alignment: .top) {
            if isShown {
                CompanionFigure(
                    mood: companion.mood, since: companion.since, isPetted: companion.isPetted,
                    paint: paint, name: name, showsName: showsName
                ) { [companion, edge] in Self.gaze(from: companion.origin, edge: edge) }
                    .transition(reduceMotion ? .opacity : .companion)
            }
        }
        .frame(width: CompanionFigure.size.width, height: CompanionFigure.size.height, alignment: .top)
        .animation(reduceMotion ? .smooth(duration: 0.25) : .spring(response: 0.62, dampingFraction: 0.68), value: isShown)
        .offset(y: edge - CompanionFigure.overlap)
        .allowsHitTesting(false)
    }

    private static func gaze(from origin: CGPoint?, edge: CGFloat) -> CGPoint? {
        guard let origin else { return nil }
        let pointer = NSEvent.mouseLocation
        let away = CGPoint(x: pointer.x - origin.x, y: origin.y - edge - CompanionFigure.drop - pointer.y)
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
