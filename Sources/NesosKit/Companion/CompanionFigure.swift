import SwiftUI

/// The companion: a flat shape and two eyes, under the edge of the island. `size` is for a scale of 1.
public struct CompanionFigure: View {
    /// The island covers this much of the top.
    nonisolated public static let overlap: CGFloat = 10
    nonisolated public static let size = CGSize(width: 120, height: 80)
    /// From the edge of the island to the middle of the body.
    nonisolated public static let drop: CGFloat = 25

    private let mood: CompanionMood
    private let since: Date
    private let isPetted: Bool
    private let paint: CompanionPaint
    private let name: String
    private let showsName: Bool
    private let scale: CGFloat
    private let gaze: () -> CGPoint?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.companionOut) private var out

    /// `gaze` is where to look from its eyes: right and down are positive, 1 is as far as they go.
    public init(
        mood: CompanionMood, since: Date, isPetted: Bool = false, paint: CompanionPaint, name: String, showsName: Bool = true,
        scale: CGFloat = 1, gaze: @escaping () -> CGPoint? = { nil }
    ) {
        self.mood = mood
        self.since = since
        self.isPetted = isPetted
        self.paint = paint
        self.name = name
        self.showsName = showsName
        self.scale = scale
        self.gaze = gaze
    }

    public var body: some View {
        let shape = CompanionShape(name: name)
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            // Without motion, one telling moment of the mood.
            let time = reduceMotion ? 3.2 : max(timeline.date.timeIntervalSince(since), 0)
            let look = gaze()
            Canvas { context, _ in
                context.scaleBy(x: scale, y: scale)
                CompanionSketch(
                    mood: mood, time: time, now: timeline.date, isPetted: isPetted, look: look, out: out,
                    paint: paint, tag: showsName ? name : "", shape: shape
                ).draw(in: context)
            }
        }
        .frame(width: Self.size.width * scale, height: Self.size.height * scale)
        .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// From 0, inside the island, to 1.
    @Entry var companionOut = 1.0
}

public extension AnyTransition {
    /// Drips from the edge of the island, and melts back into it.
    static var companion: AnyTransition { .modifier(active: Drip(out: 0), identity: Drip(out: 1)) }
}

private struct Drip: ViewModifier, Animatable {
    var out: Double

    var animatableData: Double {
        get { out }
        set { out = newValue }
    }

    func body(content: Content) -> some View { content.environment(\.companionOut, out) }
}

/// A silhouette and a pair of eyes of its own for each name.
nonisolated struct CompanionShape: Equatable {
    /// How far the outline leaves the circle, two, three and four times a turn, and where it starts.
    let waves: [(depth: Double, turn: Double)]
    let width: Double
    let eyeSpacing: Double
    let eyeHeight: Double
    let eyeTilt: Double

    init(name: String) {
        // FNV-1a: the hash of the standard library changes at each launch.
        var state: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in name.utf8 { state = (state ^ UInt64(byte)) &* 0x100_0000_01b3 }
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 40) / Double(1 << 24)
        }
        // One of the three leads, so that shapes are not all the same potato.
        let lead = Int(next() * 3)
        waves = [0.05, 0.065, 0.045].enumerated().map { index, depth in
            (depth: depth * (index == lead ? 1 : 0.3 * next()), turn: next() * 2 * .pi)
        }
        width = 1 + 0.12 * next()
        eyeSpacing = 4.6 + 1.6 * next()
        eyeHeight = 8 + 1.8 * next()
        eyeTilt = (next() - 0.5) * 0.16
    }

    static func == (a: Self, b: Self) -> Bool {
        a.width == b.width && a.eyeSpacing == b.eyeSpacing && a.eyeTilt == b.eyeTilt && zip(a.waves, b.waves).allSatisfy { $0 == $1 }
    }

    func path(radius: CGFloat, sway: Double) -> Path {
        let count = 48
        var path = Path()
        path.addLines((0..<count).map { step in
            let angle = Double(step) / Double(count) * 2 * .pi
            var reach = 1.0
            for (index, wave) in waves.enumerated() {
                reach += wave.depth * cos(Double(index + 2) * angle + wave.turn + sway * (index == 1 ? -1 : 1))
            }
            return CGPoint(x: radius * width * reach * cos(angle), y: radius * reach * sin(angle))
        })
        path.closeSubpath()
        return path
    }
}

/// One frame of the companion.
nonisolated struct CompanionSketch {
    let mood: CompanionMood
    let time: Double
    let now: Date
    let isPetted: Bool
    let look: CGPoint?
    var out = 1.0
    let paint: CompanionPaint
    /// Its name when it is shown, or nothing.
    let tag: String
    let shape: CompanionShape

    nonisolated private enum Eyes { case open, happy, closed }

    nonisolated private struct Pose {
        var x: CGFloat = 0
        var y: CGFloat = 0
        /// Above zero, wider and flatter.
        var squash: CGFloat = 0
        var tilt: Double = 0
        var eyes = Eyes.open
        var eyeHeight: CGFloat = 1
        var gaze = CGPoint.zero
        /// How open the mouth is. It only has one to eat and to yawn.
        var mouth: CGFloat = 0
    }

    private static let edge = CompanionFigure.overlap
    private static let middle = CompanionFigure.size.width / 2
    private static let radius: CGFloat = 16.5
    /// Where the middle of the body waits, above the edge.
    private static let inside: CGFloat = -21

    private func wave(_ perSecond: Double, _ phase: Double = 0) -> CGFloat { CGFloat(sin((time * perSecond + phase) * 2 * .pi)) }

    private var pose: Pose {
        var pose = Pose()
        pose.squash = 0.02 * wave(0.4)
        pose.y = 1.2 * wave(0.3)
        pose.gaze = look ?? CGPoint(x: 0.15, y: 0)
        switch mood {
        case .hello:
            let greeting = CGFloat(max(1 - time / 2.4, 0))
            pose.tilt = 0.28 * Double(greeting * wave(1.6))
            pose.y = -3 * greeting * abs(wave(1.6))
        case .curious:
            pose.tilt = 0.1 * Double(wave(0.2))
        case .listening:
            let beat = abs(wave(0.95))
            pose.eyes = .happy
            pose.tilt = 0.16 * Double(wave(0.95))
            pose.x = 2.5 * wave(0.95)
            pose.y = 3 * beat - 2
            pose.squash = 0.1 * beat - 0.05
        case .typing:
            // Reads along a line, then starts the next one.
            let line = (time / 1.3).truncatingRemainder(dividingBy: 1)
            pose.gaze = CGPoint(x: line < 0.85 ? -1 + 2 * line / 0.85 : 1 - 2 * (line - 0.85) / 0.15, y: 0.75)
            pose.y = 0.7 * abs(wave(2.6))
        case .watching:
            pose.gaze = CGPoint(x: 0, y: -0.2)
            pose.squash = 0.03 * wave(1)
        case .startled:
            let shock = CGFloat(max(1 - time / 2.5, 0))
            pose.y = time < 0.5 ? -7 * CGFloat(sin(time * 2 * .pi)) : 0
            pose.x = 2.4 * shock * wave(11)
            pose.squash = -0.16 * shock
            pose.eyeHeight = 1 + 0.45 * shock
            pose.gaze = CGPoint(x: 0, y: -0.2)
        case .asking:
            // Two small hops, a rest, two small hops.
            let turn = time.truncatingRemainder(dividingBy: 2.2)
            let hop = turn < 0.8 ? CGFloat(abs(sin(turn / 0.4 * .pi))) : 0
            pose.y = -5 * hop
            pose.squash = turn < 0.8 ? 0.08 - 0.14 * hop : 0.02 * wave(0.4)
            pose.eyeHeight = 1.15
            pose.tilt = 0.12
        case .cheering:
            let hop = abs(wave(1.1))
            pose.y = 5 - 10 * hop
            pose.squash = 0.18 * (1 - hop) - 0.08
            pose.eyes = .happy
            pose.tilt = 0.14 * Double(wave(0.55))
        case .hiding:
            // A look out, back in, then out again.
            let isIn = time < 0.3 || (1.7..<2.3).contains(time)
            pose.y = isIn ? -19 : 0
            pose.gaze = CGPoint(x: time < 2 ? -1 : 1, y: 0.8)
            pose.x = 0.7 * wave(7)
        case .eating:
            pose.mouth = 1 + 0.1 * wave(1.5)
            pose.squash = -0.05
            pose.gaze.y -= 0.5
        case .gulping:
            pose.eyes = .happy
            pose.squash = time < 0.5 ? 0.3 * CGFloat(sin(time * 2 * .pi)) : 0.1 * wave(3) * CGFloat(max(1 - time / 1.6, 0))
        case .sleeping:
            if time < 2.2 {
                let yawn = CGFloat(sin(min(time / 2.2, 1) * .pi))
                pose.eyes = yawn > 0.35 ? .closed : .open
                pose.mouth = 0.75 * yawn
                pose.squash = -0.1 * yawn
            } else {
                pose.eyes = .closed
                pose.squash = 0.1 + 0.05 * wave(0.28)
                pose.tilt = 0.12
                pose.y = 2 + 1.5 * wave(0.28)
            }
        }
        if isPetted {
            pose.eyes = .happy
            pose.mouth = 0
            pose.squash = 0.12 + 0.04 * wave(2.2)
        }
        return pose
    }

    func draw(in context: GraphicsContext) {
        let pose = pose
        let isPeek = mood.isPeek(at: now)
        let rest = pose.y + (isPeek ? 1 : CompanionFigure.drop)
        let centre = CGPoint(x: Self.middle + pose.x, y: Self.edge + Self.inside + (rest - Self.inside) * out)
        var context = context
        // The island may be glass: nothing shows through it.
        context.clip(to: Path(CGRect(x: 0, y: Self.edge - 1, width: CompanionFigure.size.width, height: CompanionFigure.size.height)))
        let paint = isPeek ? .island : paint
        if !isPeek, out > 0.8 { behind(context, centre) }
        let silhouette = shape.path(radius: Self.radius, sway: 0.25 * sin(time * 0.7))
            .applying(CGAffineTransform(scaleX: 1 + pose.squash, y: 1 - pose.squash))
            .applying(CGAffineTransform(rotationAngle: pose.tilt))
        let gap = silhouette.boundingRect.minY + centre.y - Self.edge
        if gap < 10 { liquid(context, silhouette.offsetBy(dx: centre.x, dy: centre.y), top: max(gap, 0), paint: paint) }
        var body = context
        body.translateBy(x: centre.x, y: centre.y)
        body.rotate(by: .radians(pose.tilt))
        if !isPeek {
            // Black while it touches the island, then itself.
            let soaked = max(1 - max(gap, 0) / 7, 0)
            let bounds = silhouette.boundingRect
            var skin = context
            skin.translateBy(x: centre.x, y: centre.y)
            skin.drawLayer { skin in
                skin.fill(silhouette, with: .color(paint.body))
                guard soaked > 0 else { return }
                skin.blendMode = .sourceAtop
                skin.fill(Path(bounds.insetBy(dx: -2, dy: -2)), with: .linearGradient(
                    Gradient(colors: [.black.opacity(min(soaked * 1.6, 1)), .black.opacity(0)]),
                    startPoint: CGPoint(x: 0, y: max(bounds.minY, Self.edge - centre.y)),
                    endPoint: CGPoint(x: 0, y: max(bounds.minY, Self.edge - centre.y) + 6 + 14 * soaked)
                ))
            }
        }
        body.opacity = min(max(out * 2 - 0.8, 0), 1)
        if isPeek { body.translateBy(x: 0, y: 7) }
        face(body, pose, paint, isPeek: isPeek, opening: isPeek ? min(max(out * 1.6 - 0.6, 0.15), 1) : 1)
        if out > 0.8 { around(context, centre, isPeek: isPeek) }
    }

    /// The edge of the island and the body as one liquid: blurred together, then cut sharp again.
    private func liquid(_ context: GraphicsContext, _ silhouette: Path, top: CGFloat, paint: CompanionPaint) {
        var goo = context
        goo.clipToLayer { layer in
            layer.addFilter(.alphaThreshold(min: 0.5))
            layer.addFilter(.blur(radius: 5))
            layer.drawLayer { shapes in
                shapes.fill(Path(CGRect(x: -20, y: -20, width: CompanionFigure.size.width + 40, height: Self.edge + 18.5)), with: .color(.black))
                shapes.fill(silhouette, with: .color(.black))
            }
        }
        let bounds = silhouette.boundingRect
        // Below the shoulders the sharp body takes over.
        let area = Path(CGRect(x: 0, y: 0, width: CompanionFigure.size.width, height: paint.body == .black ? CompanionFigure.size.height : max(bounds.midY, Self.edge + 9)))
        goo.fill(area, with: .linearGradient(
            Gradient(colors: [.black, paint.body]),
            startPoint: CGPoint(x: 0, y: Self.edge + top), endPoint: CGPoint(x: 0, y: Self.edge + top + 20 - 2 * min(top, 7))
        ))
    }

    private func face(_ context: GraphicsContext, _ pose: Pose, _ paint: CompanionPaint, isPeek: Bool, opening: Double) {
        let ink = GraphicsContext.Shading.color(paint.eyes)
        let isBlinking = pose.eyes == .open && time.truncatingRemainder(dividingBy: 3.7) > 3.57
        // The whole eyes move: they have no pupils.
        let reach: CGFloat = isPeek ? 0.45 : 1
        let place = CGPoint(x: pose.gaze.x * 4.2 * reach, y: -1.5 + pose.gaze.y * 4 * reach - 3.5 * pose.mouth)
        for side in [-1.0, 1.0] {
            var eye = context
            eye.translateBy(x: place.x + side * shape.eyeSpacing, y: place.y)
            switch pose.eyes {
            case .open:
                eye.rotate(by: .radians(shape.eyeTilt))
                let height = isBlinking ? 2 : shape.eyeHeight * pose.eyeHeight * (1 - 0.25 * pose.mouth) * opening
                eye.fill(Path(roundedRect: CGRect(x: -1.8, y: -height / 2, width: 3.6, height: height), cornerRadius: 1.8), with: ink)
            case .happy:
                var lid = Path()
                lid.addArc(center: CGPoint(x: 0, y: 1.6), radius: 3, startAngle: .degrees(190), endAngle: .degrees(350), clockwise: false)
                eye.stroke(lid, with: ink, style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            case .closed:
                eye.fill(Path(roundedRect: CGRect(x: -3.4, y: 0, width: 6.8, height: 2.4), cornerRadius: 1.2), with: ink)
            }
        }
        if pose.mouth > 0.05 {
            let width = 6 + 5 * pose.mouth, height = 9 * pose.mouth
            context.fill(Path(roundedRect: CGRect(x: place.x * 0.6 - width / 2, y: 2, width: width, height: height), cornerRadius: min(width, height) / 2), with: ink)
        }
    }

    // MARK: Around it

    private func behind(_ context: GraphicsContext, _ centre: CGPoint) {
        if case .watching(let end) = mood {
            // The last minute, all around it.
            let left = min(max(end.timeIntervalSince(now) / 60, 0), 1)
            let ring = CGRect(x: centre.x - 23, y: centre.y - 23, width: 46, height: 46)
            context.stroke(Path(ellipseIn: ring), with: .color(.orange.opacity(0.25)), lineWidth: 2.6)
            var arc = Path()
            arc.addArc(center: centre, radius: 23, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * left), clockwise: false)
            context.stroke(arc, with: .color(.orange), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        }
        guard mood == .cheering else { return }
        let colors = CompanionColor.allCases.filter { $0 != .black }.map(\.color)
        for index in 0..<10 {
            // Two bursts of dots.
            let age = time - (index % 2 == 0 ? 0.15 : 1.4)
            guard age > 0, age < 1.2 else { continue }
            let spread = 1 - pow(1 - age / 1.2, 3)
            let angle = Double(index) / 10 * 2 * .pi + 0.3
            let size = 4.4 * (1 - age / 1.2)
            let dot = CGPoint(x: centre.x + cos(angle) * (16 + 24 * spread), y: centre.y + sin(angle) * (14 + 16 * spread))
            context.fill(Path(ellipseIn: CGRect(x: dot.x - size / 2, y: dot.y - size / 2, width: size, height: size)), with: .color(colors[index % colors.count]))
        }
    }

    private func around(_ context: GraphicsContext, _ centre: CGPoint, isPeek: Bool) {
        switch mood {
        case .listening:
            pill(context, x: centre.x + 23)
            for (index, speed) in [2.1, 1.5, 2.6].enumerated() {
                let height = 3 + 6 * abs(wave(speed / 2, Double(index) * 0.2))
                bar(context, x: centre.x + 29.4 + CGFloat(index) * 4.6, middle: Self.edge + CompanionFigure.drop, height: height)
            }
        case .asking:
            let badge = CGRect(x: centre.x + 10, y: centre.y - 21, width: 15, height: 15)
            context.fill(Path(ellipseIn: badge), with: .color(.orange))
            context.draw(
                Text(verbatim: "?").font(.system(size: 10.5, weight: .heavy, design: .rounded)).foregroundStyle(.white),
                at: CGPoint(x: badge.midX, y: badge.midY)
            )
        case .sleeping where time > 2.2:
            rise(context, "z", from: CGPoint(x: centre.x + 22, y: centre.y + 20), size: 12, color: .white)
        default:
            break
        }
        if isPetted { rise(context, "♥", from: CGPoint(x: centre.x + 22, y: centre.y + (isPeek ? 22 : -2)), size: 12, color: .pink) }
        if mood == .hello, !tag.isEmpty {
            let label = context.resolve(Text(verbatim: tag).font(.system(size: 9.5, weight: .semibold, design: .rounded)).foregroundStyle(.white))
            let size = label.measure(in: CGSize(width: 96, height: 14))
            let frame = CGRect(x: Self.middle - size.width / 2 - 6, y: 60, width: size.width + 12, height: 15)
            var faded = context
            faded.opacity = min(max((time - 0.4) * 4, 0), 1)
            faded.fill(Path(roundedRect: frame, cornerRadius: 7.5), with: .color(.black.opacity(0.8)))
            faded.draw(label, in: CGRect(x: frame.minX + 6, y: frame.midY - size.height / 2, width: size.width, height: size.height))
        }
    }

    /// A piece of the island, so that small things read on any wallpaper.
    private func pill(_ context: GraphicsContext, x: CGFloat) {
        let frame = CGRect(x: x, y: Self.edge + CompanionFigure.drop - 8, width: 22, height: 16)
        context.fill(Path(roundedRect: frame, cornerRadius: 8), with: .color(.black))
    }

    private func bar(_ context: GraphicsContext, x: CGFloat, middle: CGFloat, height: CGFloat) {
        context.fill(Path(roundedRect: CGRect(x: x - 1.4, y: middle - height / 2, width: 2.8, height: height), cornerRadius: 1.4), with: .color(paint.accent))
    }

    private func rise(_ context: GraphicsContext, _ text: String, from start: CGPoint, size: CGFloat, color: Color) {
        for index in 0..<2 {
            let progress = (time / 2.6 + Double(index) / 2).truncatingRemainder(dividingBy: 1)
            var piece = context
            piece.opacity = min(progress * 5, (1 - progress) * 2.5, 1)
            piece.addFilter(.shadow(color: .black.opacity(0.5), radius: 1.2))
            piece.draw(
                Text(verbatim: text).font(.system(size: size * (0.7 + 0.4 * progress), weight: .bold, design: .rounded)).foregroundStyle(color),
                at: CGPoint(x: start.x + 3 * sin(progress * 2 * .pi) + 5 * progress, y: start.y - 18 * progress)
            )
        }
    }
}
