import AppKit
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
    private let gesture: CompanionGesture?
    private let isPetted: Bool
    private let isOnCall: Bool
    private let paint: CompanionPaint
    private let name: String
    private let showsName: Bool
    private let scale: CGFloat
    private let stance: CompanionStance

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.companionOut) private var out

    public init(
        mood: CompanionMood, since: Date, gesture: CompanionGesture? = nil, isPetted: Bool = false, isOnCall: Bool = false, paint: CompanionPaint, name: String, showsName: Bool = true,
        scale: CGFloat = 1, onlyEyes: Bool = false
    ) {
        self.mood = mood
        self.since = since
        self.gesture = gesture
        self.isPetted = isPetted
        self.isOnCall = isOnCall
        self.paint = paint
        self.name = name
        self.showsName = showsName
        self.scale = scale
        stance = onlyEyes ? .peeking : .hanging
    }

    public var body: some View {
        CompanionCanvas(
            mood: mood, since: since, gesture: gesture, isPetted: isPetted, isOnCall: isOnCall, out: out, paint: paint, name: name, tag: showsName ? name : "",
            scale: scale, isStill: reduceMotion, stance: stance
        )
        .frame(width: Self.size.width * scale, height: Self.size.height * scale)
        .accessibilityHidden(true)
    }
}

/// How the companion holds itself where it is.
nonisolated enum CompanionStance {
    /// Out, under the edge of the island. Small moments only show its eyes.
    case hanging
    /// Only its eyes, whatever happens.
    case peeking
    /// On something.
    case sitting
    /// In a room of its own, as high as the closed island.
    case inside
}

/// The companion in the island, beside the notch. In black, only its eyes show.
public struct CompanionInside: View {
    nonisolated static let middle: CGFloat = 27
    nonisolated private static let room: CGFloat = 52

    let mood: CompanionMood
    let since: Date
    let gesture: CompanionGesture?
    let isPetted: Bool
    let isOnCall: Bool
    let paint: CompanionPaint
    let name: String
    let height: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        mood: CompanionMood, since: Date, gesture: CompanionGesture? = nil, isPetted: Bool = false, isOnCall: Bool = false, paint: CompanionPaint, name: String, height: CGFloat
    ) {
        self.mood = mood
        self.since = since
        self.gesture = gesture
        self.isPetted = isPetted
        self.isOnCall = isOnCall
        self.paint = paint
        self.name = name
        self.height = height
    }

    public var body: some View {
        let scale = height / Self.room
        CompanionCanvas(
            mood: mood, since: since, gesture: gesture, isPetted: isPetted, isOnCall: isOnCall, out: 1, paint: paint, name: name, tag: "", scale: scale,
            isStill: reduceMotion, stance: .inside
        )
        .frame(width: CompanionFigure.size.width * scale, height: height)
        .accessibilityHidden(true)
    }
}

/// The companion on a progress bar, dancing or asleep. Its feet are at the bottom of the view.
public struct CompanionSitter: View {
    private static let scale: CGFloat = 0.45
    public static let size = CGSize(width: CompanionFigure.size.width * scale, height: 52 * scale)

    private let companion: Companion
    private let isAsleep: Bool

    @AppStorage(CompanionSettings.name.key) private var name = CompanionSettings.name.defaultValue
    @AppStorage(CompanionSettings.sits.key) private var sits = CompanionSettings.sits.defaultValue
    @AppStorage(CompanionSettings.color.key) private var color = CompanionSettings.color.defaultValue
    @AppStorage(CompanionSettings.followsActivity.key) private var followsActivity = CompanionSettings.followsActivity.defaultValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(companion: Companion, isAsleep: Bool) {
        self.companion = companion
        self.isAsleep = isAsleep
    }

    private var paint: CompanionPaint {
        if followsActivity, let tint = companion.tint { return CompanionPaint(tint: tint) }
        let color = CompanionColor(rawValue: color) ?? .violet
        // Black on black would only leave its eyes.
        return color == .black ? CompanionPaint(tint: .white) : color.paint
    }

    public var body: some View {
        if sits, companion.canSit {
            CompanionCanvas(
                mood: isAsleep ? .sleeping : .listening, since: .distantPast, gesture: nil, isPetted: false, isOnCall: false, out: 1, paint: paint, name: name,
                tag: "", scale: Self.scale, isStill: reduceMotion, stance: .sitting
            )
            .frame(width: Self.size.width, height: Self.size.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.opacity)
        }
    }
}

/// Draws at its own pace, without going through SwiftUI for each frame.
private struct CompanionCanvas: NSViewRepresentable {
    let mood: CompanionMood
    let since: Date
    let gesture: CompanionGesture?
    let isPetted: Bool
    let isOnCall: Bool
    let out: Double
    let paint: CompanionPaint
    let name: String
    let tag: String
    let scale: CGFloat
    let isStill: Bool
    let stance: CompanionStance

    func makeNSView(context: Context) -> CompanionNSView { CompanionNSView() }

    func updateNSView(_ view: CompanionNSView, context: Context) { view.show(self) }

    func sketch(shape: CompanionShape, gaze: CompanionGaze) -> CompanionSketch {
        // Without motion, one telling moment of the mood.
        CompanionSketch(
            mood: mood, time: isStill ? 3.2 : max(Date.now.timeIntervalSince(since), 0), now: .now, gesture: isStill ? nil : gesture,
            isPetted: isPetted, isOnCall: isOnCall, gaze: gaze,
            out: out, stance: stance, paint: paint, tag: tag, shape: shape
        )
    }
}

private final class CompanionNSView: NSView {
    private var figure: CompanionCanvas?
    private var shape = CompanionShape(name: "")
    private var link: CADisplayLink?
    /// Its own layer: a view that needs display makes SwiftUI lay the whole island out again.
    private let picture = CALayer()
    private var page: CGContext?
    private var gaze = CompanionGaze()
    private var rate: Float = 0

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(picture)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func show(_ figure: CompanionCanvas) {
        if figure.name != self.figure?.name { shape = CompanionShape(name: figure.name) }
        self.figure = figure
        draw()
        follow()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        draw()
        follow()
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        draw()
    }

    private func follow() {
        guard let figure, window != nil, !figure.isStill else {
            link?.invalidate()
            link = nil
            return
        }
        if link == nil {
            link = displayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
            rate = 0
        }
        let rate = figure.mood.frameRate(isPetted: figure.isPetted, isFollowing: gaze.isFollowing, isActing: figure.gesture != nil)
        guard rate != self.rate else { return }
        self.rate = rate
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: rate / 2, maximum: rate, preferred: rate)
    }

    @objc private func tick() {
        draw()
        follow()
    }

    private func draw() {
        guard let figure, let window, bounds.width > 0 else { return }
        // On something, it minds its own business.
        if figure.stance != .sitting {
            let middle = window.convertPoint(toScreen: convert(CGPoint(x: bounds.midX, y: bounds.midY), to: nil))
            gaze.follow(NSEvent.mouseLocation, from: middle, at: CACurrentMediaTime())
        }
        let scale = window.backingScaleFactor
        let width = Int(bounds.width * scale), height = Int(bounds.height * scale)
        if page?.width != width || page?.height != height {
            page = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        }
        guard let page else { return }
        page.clear(CGRect(x: 0, y: 0, width: width, height: height))
        page.scoped { context in
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: scale * figure.scale, y: -scale * figure.scale)
            figure.sketch(shape: shape, gaze: gaze).draw(in: context)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.frame = bounds
        picture.contentsScale = scale
        picture.contents = page.makeImage()
        CATransaction.commit()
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

    /// How far the outline is from the middle, all around.
    func reach(sway: Double, count: Int = 48) -> [Double] {
        (0..<count).map { step in
            let angle = Double(step) / Double(count) * 2 * .pi
            var reach = 1.0
            for (index, wave) in waves.enumerated() {
                reach += wave.depth * cos(Double(index + 2) * angle + wave.turn + sway * (index == 1 ? -1 : 1))
            }
            return reach
        }
    }

    func path(radius: CGFloat, sway: Double) -> CGPath {
        let reach = reach(sway: sway)
        let path = CGMutablePath()
        path.addLines(between: reach.enumerated().map { step, reach in
            let angle = Double(step) / 48 * 2 * .pi
            return CGPoint(x: radius * width * reach * cos(angle), y: radius * reach * sin(angle))
        })
        path.closeSubpath()
        return path
    }
}

private extension Color {
    nonisolated var cg: CGColor { NSColor(self).usingColorSpace(.sRGB)?.cgColor ?? .black }
}

private extension CGColor {
    /// `amount` of black in it.
    nonisolated func darkened(_ amount: Double) -> CGColor {
        let parts = (components ?? [0, 0, 0, 1]).map { $0 * (1 - amount) }
        return CGColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: 1)
    }
}

private extension CGContext {
    nonisolated func scoped(_ work: (CGContext) -> Void) {
        saveGState()
        work(self)
        restoreGState()
    }

    nonisolated func fill(_ path: CGPath, with color: CGColor) {
        setFillColor(color)
        addPath(path)
        fillPath()
    }

    nonisolated func fillRounded(_ rect: CGRect, radius: CGFloat, with color: CGColor) {
        let radius = min(radius, rect.width / 2, rect.height / 2)
        fill(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil), with: color)
    }

    nonisolated func fillDown(from top: CGFloat, to bottom: CGFloat, _ first: CGColor, _ last: CGColor) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [first, last] as CFArray, locations: nil) else { return }
        drawLinearGradient(
            gradient, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: bottom), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    nonisolated func write(_ text: NSAttributedString, centredAt point: CGPoint) {
        let size = text.size()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: self, flipped: true)
        text.draw(at: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2))
        NSGraphicsContext.restoreGraphicsState()
    }
}

nonisolated private func label(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor = .white) -> NSAttributedString {
    let plain = NSFont.systemFont(ofSize: size, weight: weight)
    let font = plain.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? plain
    return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
}

/// One frame of the companion.
nonisolated struct CompanionSketch {
    let mood: CompanionMood
    let time: Double
    let now: Date
    var gesture: CompanionGesture?
    let isPetted: Bool
    var isOnCall = false
    var gaze = CompanionGaze()
    var out = 1.0
    var stance = CompanionStance.hanging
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
        var winks = false
        /// How far the tongue hangs.
        var tongue: CGFloat = 0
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
        let look = gaze.eyes ?? CGPoint(x: 0.15, y: 0)
        pose.gaze = look
        switch mood {
        case .hello:
            let greeting = CGFloat(max(1 - time / 2.4, 0))
            pose.tilt = 0.28 * Double(greeting * wave(1.6))
            pose.y = -3 * greeting * abs(wave(1.6))
        case .curious:
            pose.tilt = 0.05 * Double(wave(0.2)) + 0.12 * look.x
            pose.x = 2 * look.x
        case .listening:
            dance(&pose)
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
            pose.tilt = 0.12 * (look.x < 0 ? -1 : 1) * min(abs(look.x) * 4, 1)
        case .cheering:
            let hop = abs(wave(1.1))
            pose.y = 5 - 10 * hop
            pose.squash = 0.18 * (1 - hop) - 0.08
            pose.eyes = .happy
            pose.tilt = 0.14 * Double(wave(0.55))
            if gesture == .flip {
                // Head over heels, during the second hop.
                let turn = min(max((time - 0.48) / 0.4, 0), 1)
                pose.tilt = turn * turn * (3 - 2 * turn) * 2 * .pi
                if turn > 0, turn < 1 { pose.y -= 4 * CGFloat(sin(turn * .pi)) }
            }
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
        case .hungry:
            // Its belly rumbles, and it looks up at the empty battery.
            let rumble = max(wave(0.45), 0)
            pose.squash = -0.09 + 0.025 * wave(9) * rumble
            pose.x = 0.6 * wave(9) * rumble
            pose.y = 2
            pose.gaze = CGPoint(x: 0.7, y: -0.2)
            pose.mouth = 0.42 + 0.1 * rumble
        case .hot:
            // Pants, its tongue out.
            let breath = wave(1.7)
            pose.squash = 0.1 + 0.06 * breath
            pose.y = 2 + breath
            pose.eyeHeight = 0.5
            pose.mouth = 0.4 + 0.1 * breath
            pose.tongue = 1 + 0.25 * breath
        case .calling:
            // Speaks, listens, nods.
            let speaks = time.truncatingRemainder(dividingBy: 3) < 1.7
            pose.mouth = speaks ? 0.18 + 0.22 * abs(wave(2.3)) : 0
            pose.tilt = 0.07 * Double(wave(0.4))
            if !speaks { pose.y += 1.8 * abs(wave(1.2)) }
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
        if mood == .typing || mood.isSameKind(as: .watching(until: now)) {
            // Busy, but a pointer that moves is worth a look.
            let glance = gaze.attention
            pose.gaze = CGPoint(x: pose.gaze.x + (look.x - pose.gaze.x) * glance, y: pose.gaze.y + (look.y - pose.gaze.y) * glance)
        }
        act(&pose)
        if isPetted {
            pose.eyes = .happy
            pose.mouth = 0
            pose.tongue = 0
            pose.squash = 0.12 + 0.04 * wave(2.2)
        }
        return pose
    }

    private func dance(_ pose: inout Pose) {
        pose.eyes = .happy
        var style = gesture
        var energy: CGFloat = 1
        if stance == .sitting {
            // It stays there for whole songs, and changes from time to time.
            let turn = now.timeIntervalSinceReferenceDate / 16
            style = CompanionGesture.dances[Int(turn) % CompanionGesture.dances.count]
            let part = turn - turn.rounded(.down)
            energy = CGFloat(min(part * 30, (1 - part) * 30, 1))
        }
        let beat = abs(wave(0.95))
        switch style {
        case .bounce:
            pose.y = 3 - 6 * beat * energy
            pose.squash = (0.14 - 0.2 * beat) * energy
        case .nod:
            pose.tilt = 0.1 * Double(energy) * (wave(0.24) > 0 ? 1 : -1) * Double(min(abs(wave(0.24)) * 4, 1))
            pose.squash = 0.15 * beat * energy
            pose.y = 2.5 * beat * energy
        default:
            pose.tilt = 0.16 * Double(wave(0.95) * energy)
            pose.x = 2.5 * wave(0.95) * energy
            pose.y = 3 * beat * energy - 2
            pose.squash = (0.1 * beat - 0.05) * energy
        }
    }

    /// How long ago its gesture began, while it lasts.
    private var acting: TimeInterval? {
        guard let gesture, !isPetted else { return nil }
        let age = time - CompanionGesture.choices(for: mood).start
        return age >= 0 && age < gesture.length ? age : nil
    }

    private func act(_ pose: inout Pose) {
        guard let gesture, let age = acting else { return }
        let part = age / gesture.length
        let swell = CGFloat(sin(part * .pi))
        switch gesture {
        case .yawn:
            pose.mouth = 0.75 * swell
            pose.squash = -0.1 * swell
            if swell > 0.4 { pose.eyes = .closed }
        case .stretch:
            if part < 0.65 {
                let up = CGFloat(sin(part / 0.65 * .pi))
                pose.squash = -0.2 * up
                pose.y -= 2 * up
                pose.x += 0.4 * up * wave(9)
                if up > 0.3 { pose.eyes = .closed }
            } else {
                pose.squash = 0.12 * wave(3) * CGFloat((1 - part) / 0.35)
            }
        case .sneeze:
            if age < 1 {
                // It comes…
                let up = CGFloat(age * age)
                pose.squash = -0.12 * up
                pose.tilt -= 0.16 * Double(up)
                pose.gaze.y -= up
                pose.eyeHeight = 1 - 0.55 * up
                pose.mouth = 0.3 * up
            } else {
                let blow = CGFloat(exp(-(age - 1) * 5))
                pose.squash = 0.26 * blow
                pose.y += 5 * blow
                pose.tilt += 0.12 * Double(blow)
                if age < 1.4 { pose.eyes = .closed }
            }
        case .scratch:
            let rub = min(swell * 2, 1)
            pose.tilt = 0.22 * Double(rub)
            pose.x += (1.2 * wave(7) - 2) * rub
            pose.squash = 0.05 * wave(7) * rub
            if rub > 0.6 { pose.eyes = .happy }
        case .wink:
            pose.tilt += 0.14 * Double(swell)
            pose.winks = (0.25..<0.7).contains(part)
        case .lookAround:
            // Left, right, then back.
            let side = CGFloat(-sin(part * 2 * .pi))
            pose.gaze = CGPoint(x: max(min(side * 1.8, 1), -1), y: -0.25)
            pose.tilt = 0.12 * Double(side)
        case .sway, .bounce, .nod, .hop, .flip:
            break
        }
    }

    /// In a context whose y points down.
    func draw(in context: CGContext) {
        let pose = pose
        let isPeek = stance == .peeking || (stance == .hanging && mood.isPeek(at: now))
        let isHanging = stance == .hanging || stance == .peeking
        let rest: CGFloat = switch stance {
        case .hanging: pose.y + (isPeek ? 1 : CompanionFigure.drop)
        case .peeking: 1 + (mood == .hiding ? pose.y : pose.y * 0.25)
        case .sitting: CompanionFigure.drop + min(pose.y, 0)
        case .inside: CompanionInside.middle - Self.edge + (mood == .hiding ? pose.y : pose.y * 0.7)
        }
        let centre = CGPoint(x: Self.middle + pose.x, y: Self.edge + Self.inside + (rest - Self.inside) * out)
        // The island may be glass: nothing shows through it.
        if isHanging { context.clip(to: CGRect(x: 0, y: Self.edge - 1, width: CompanionFigure.size.width, height: CompanionFigure.size.height)) }
        let paint = isPeek ? .island : paint
        if !isPeek, out > 0.8 { behind(context, centre) }
        skin(context, pose, centre, paint)
        context.scoped { body in
            body.translateBy(x: centre.x, y: centre.y)
            body.rotate(by: pose.tilt)
            body.setAlpha(min(max(out * 2 - 0.8, 0), 1))
            if isPeek { body.translateBy(x: 0, y: 7) }
            face(body, pose, paint, isPeek: isPeek, opening: isPeek ? min(max(out * 1.6 - 0.6, 0.15), 1) : 1)
            if !isPeek, isOnCall || mood == .calling { headset(body, pose) }
        }
        if out > 0.8, stance != .sitting { around(context, centre, isPeek: isPeek) }
    }

    private func skin(_ context: CGContext, _ pose: Pose, _ centre: CGPoint, _ paint: CompanionPaint) {
        let sway = 0.25 * sin(time * 0.7)
        var place = CGAffineTransform(translationX: centre.x, y: centre.y).rotated(by: pose.tilt)
            .scaledBy(x: 1 + pose.squash, y: 1 - pose.squash)
        let path = shape.path(radius: Self.radius, sway: sway)
        guard let silhouette = path.copy(using: &place) else { return }
        let bounds = silhouette.boundingBoxOfPath
        let gap = stance == .sitting || stance == .inside ? .infinity : bounds.minY - Self.edge
        // Black while it touches the island, then itself.
        let soaked = max(1 - max(gap, 0) / 7, 0)
        let color = paint.body.cg
        let top = max(bounds.minY, Self.edge)
        context.scoped { skin in
            if gap < Self.reach, let liquid = liquid(around: bounds, place: place, sway: sway, scale: abs(context.ctm.a)) {
                skin.clip(to: liquid.area, mask: liquid.mask)
            } else {
                skin.addPath(silhouette)
                skin.clip()
            }
            skin.fillDown(from: top, to: top + 6 + 14 * soaked, color.darkened(min(soaked * 1.6, 1)), color)
        }
    }

    /// The island and the body attract each other within this distance.
    private static let reach: CGFloat = 14

    /// The edge of the island and the body as one liquid: the two distances to them, blended where both are close.
    private func liquid(around bounds: CGRect, place: CGAffineTransform, sway: Double, scale: CGFloat) -> (mask: CGImage, area: CGRect)? {
        let area = CGRect(
            x: (bounds.minX - Self.reach).rounded(.down), y: Self.edge - 1,
            width: (bounds.width + 2 * Self.reach).rounded(.up) + 1, height: max(bounds.maxY - Self.edge, 0).rounded(.up) + 6
        )
        let columns = Int(area.width * scale), rows = Int(area.height * scale)
        guard columns > 0, rows > 0 else { return nil }
        let outline = shape.reach(sway: sway, count: 64)
        let back = place.inverted()
        let reach = Double(Self.reach), radius = Double(Self.radius)
        var pixels = [UInt8](repeating: 0, count: columns * rows)
        for row in 0..<rows {
            let y = area.minY + (Double(row) + 0.5) / scale
            // A little above the edge, so that its own line does not show.
            let toIsland = y - Self.edge + 1.5
            for column in 0..<columns {
                let point = CGPoint(x: area.minX + (Double(column) + 0.5) / scale, y: y).applying(back)
                let x = point.x / shape.width
                let distance = (x * x + point.y * point.y).squareRoot()
                var toBody = distance - radius
                if abs(toBody) < reach {
                    let turn = (atan2(point.y, x) / (2 * .pi) + 1) * 64
                    let step = Int(turn), part = turn - Double(step)
                    toBody = distance - radius * (outline[step & 63] * (1 - part) + outline[(step + 1) & 63] * part)
                }
                let near = max(reach - abs(toIsland - toBody), 0) / reach
                let blended = min(toIsland, toBody) - near * near * reach / 4
                pixels[row * columns + column] = UInt8(min(max(0.5 - blended * scale, 0), 1) * 255)
            }
        }
        // Core Graphics counts the rows of an image upwards here.
        var upward = [UInt8]()
        upward.reserveCapacity(pixels.count)
        for row in (0..<rows).reversed() { upward += pixels[row * columns..<(row + 1) * columns] }
        guard let provider = CGDataProvider(data: Data(upward) as CFData),
              let mask = CGImage(
                  width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: columns,
                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: provider, decode: nil,
                  shouldInterpolate: true, intent: .defaultIntent
              ) else { return nil }
        return (mask, CGRect(x: area.minX, y: area.minY, width: CGFloat(columns) / scale, height: CGFloat(rows) / scale))
    }

    private func face(_ context: CGContext, _ pose: Pose, _ paint: CompanionPaint, isPeek: Bool, opening: Double) {
        let ink = paint.eyes.cg
        let isBlinking = pose.eyes == .open && (gaze.isBlinking || time.truncatingRemainder(dividingBy: 3.7) > 3.57)
        // The whole eyes move: they have no pupils.
        let reach: CGFloat = isPeek ? 0.45 : 1
        let place = CGPoint(x: pose.gaze.x * 4.2 * reach, y: -1.5 + pose.gaze.y * 4 * reach - 3.5 * pose.mouth)
        for side in [-1.0, 1.0] {
            context.scoped { eye in
                eye.translateBy(x: place.x + side * shape.eyeSpacing, y: place.y)
                switch pose.winks && side > 0 ? .happy : pose.eyes {
                case .open:
                    eye.rotate(by: shape.eyeTilt)
                    let height = isBlinking ? 2 : shape.eyeHeight * pose.eyeHeight * (1 - 0.25 * pose.mouth) * opening
                    eye.fillRounded(CGRect(x: -1.8, y: -height / 2, width: 3.6, height: height), radius: 1.8, with: ink)
                case .happy:
                    eye.setStrokeColor(ink)
                    eye.setLineWidth(2.6)
                    eye.setLineCap(.round)
                    eye.addArc(center: CGPoint(x: 0, y: 1.6), radius: 3, startAngle: 190 * .pi / 180, endAngle: 350 * .pi / 180, clockwise: false)
                    eye.strokePath()
                case .closed:
                    eye.fillRounded(CGRect(x: -3.4, y: 0, width: 6.8, height: 2.4), radius: 1.2, with: ink)
                }
            }
        }
        if pose.mouth > 0.05 {
            let width = 6 + 5 * pose.mouth, height = 9 * pose.mouth
            context.fillRounded(CGRect(x: place.x * 0.6 - width / 2, y: 2, width: width, height: height), radius: 10, with: ink)
            if pose.tongue > 0 {
                let tongue = CGRect(x: place.x * 0.6 - 2.4, y: 1 + height * 0.6, width: 4.8, height: 5.5 * pose.tongue)
                context.fillRounded(tongue, radius: 2.4, with: CGColor(srgbRed: 1, green: 0.42, blue: 0.5, alpha: 1))
            }
        }
    }

    /// Light, so that it reads on the island and on every colour.
    private func headset(_ context: CGContext, _ pose: Pose) {
        let side = Self.radius * shape.width * (1 + pose.squash), top = Self.radius * (1 - pose.squash)
        let light = CGColor(gray: 0.93, alpha: 1), dark = CGColor(gray: 0.28, alpha: 1)
        context.setStrokeColor(light)
        context.setLineWidth(2.4)
        context.setLineCap(.round)
        context.scoped { band in
            band.scaleBy(x: side, y: top + 1.5)
            band.addArc(center: .zero, radius: 1, startAngle: .pi * 1.02, endAngle: .pi * 1.98, clockwise: false)
        }
        context.strokePath()
        for end in [-1.0, 1.0] {
            context.fillRounded(CGRect(x: end * side - 3, y: -4.5, width: 6, height: 10), radius: 3, with: light)
            context.fillRounded(CGRect(x: end * side - 1.2, y: -2, width: 2.4, height: 5), radius: 1.2, with: dark)
        }
        // The microphone, from the left ear to the mouth.
        context.setLineWidth(1.6)
        context.move(to: CGPoint(x: -side, y: 5))
        context.addQuadCurve(to: CGPoint(x: -7.5, y: 9), control: CGPoint(x: -side + 1, y: 10.5))
        context.strokePath()
        context.fillRounded(CGRect(x: -9, y: 7.4, width: 4, height: 3.2), radius: 1.6, with: light)
    }

    // MARK: Around it

    private func behind(_ context: CGContext, _ centre: CGPoint) {
        if case .watching(let end) = mood {
            // The last minute, all around it.
            let left = min(max(end.timeIntervalSince(now) / 60, 0), 1)
            let orange = NSColor.systemOrange
            context.scoped { ring in
                ring.setLineWidth(2.6)
                ring.setLineCap(.round)
                ring.setStrokeColor(orange.withAlphaComponent(0.25).cgColor)
                ring.strokeEllipse(in: CGRect(x: centre.x - 23, y: centre.y - 23, width: 46, height: 46))
                ring.setStrokeColor(orange.cgColor)
                ring.addArc(center: centre, radius: 23, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * left, clockwise: false)
                ring.strokePath()
            }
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
            context.setFillColor(colors[index % colors.count].cg)
            context.fillEllipse(in: CGRect(x: dot.x - size / 2, y: dot.y - size / 2, width: size, height: size))
        }
    }

    private func around(_ context: CGContext, _ centre: CGPoint, isPeek: Bool) {
        switch mood {
        case .listening where stance == .hanging:
            // A piece of the island, so that the bars read on any wallpaper.
            let middle = Self.edge + CompanionFigure.drop
            context.fillRounded(CGRect(x: centre.x + 23, y: middle - 8, width: 22, height: 16), radius: 8, with: .black)
            for (index, speed) in [2.1, 1.5, 2.6].enumerated() {
                let height = 3 + 6 * abs(wave(speed / 2, Double(index) * 0.2))
                let bar = CGRect(x: centre.x + 28 + CGFloat(index) * 4.6, y: middle - height / 2, width: 2.8, height: height)
                context.fillRounded(bar, radius: 1.4, with: paint.accent.cg)
            }
        case .asking:
            let badge = CGRect(x: centre.x + (isPeek ? 20 : 10), y: centre.y + (isPeek ? 4 : -21), width: 15, height: 15)
            context.setFillColor(NSColor.systemOrange.cgColor)
            context.fillEllipse(in: badge)
            context.write(label("?", size: 10.5, weight: .heavy), centredAt: CGPoint(x: badge.midX, y: badge.midY))
        case .hungry:
            // An empty battery, blinking.
            let left = centre.x + (isPeek ? 20 : 11), top = centre.y + (isPeek ? 7 : -19)
            context.scoped { battery in
                battery.setAlpha(0.65 + 0.35 * Double(wave(0.8)))
                battery.fillRounded(CGRect(x: left - 1.5, y: top - 1.5, width: 20, height: 12), radius: 4, with: .black)
                battery.setStrokeColor(.white)
                battery.setLineWidth(1.3)
                battery.addPath(CGPath(roundedRect: CGRect(x: left, y: top, width: 15, height: 9), cornerWidth: 2.6, cornerHeight: 2.6, transform: nil))
                battery.strokePath()
                battery.fillRounded(CGRect(x: left + 15.7, y: top + 2.8, width: 1.6, height: 3.4), radius: 0.8, with: .white)
                battery.fillRounded(CGRect(x: left + 1.8, y: top + 1.8, width: 3, height: 5.4), radius: 1.2, with: NSColor.systemRed.cgColor)
            }
        case .hot:
            // Drops run down its sides.
            for index in 0..<3 {
                let part = (time / 1.5 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                let end: CGFloat = index == 1 ? -1 : 1
                let drop = CGPoint(x: centre.x + end * (14 + 6 * CGFloat(part) + CGFloat(index)), y: centre.y - 14 + 24 * CGFloat(part * part))
                let path = CGMutablePath()
                path.move(to: CGPoint(x: drop.x, y: drop.y - 4))
                path.addQuadCurve(to: CGPoint(x: drop.x, y: drop.y + 2.6), control: CGPoint(x: drop.x + 4.4, y: drop.y + 2.6))
                path.addQuadCurve(to: CGPoint(x: drop.x, y: drop.y - 4), control: CGPoint(x: drop.x - 4.4, y: drop.y + 2.6))
                context.scoped { water in
                    water.setAlpha(min(part * 6, (1 - part) * 3, 1))
                    water.fill(path, with: CGColor(srgbRed: 0.45, green: 0.8, blue: 1, alpha: 1))
                }
            }
        case .sleeping where time > 2.2:
            rise(context, "z", from: CGPoint(x: centre.x + 22, y: centre.y + (isPeek ? 20 : 2)), color: .white)
        default:
            break
        }
        if gesture == .sneeze, let age = acting, age > 1 { spray(context, centre, isPeek: isPeek, age: age - 1) }
        if isPetted { rise(context, "♥", from: CGPoint(x: centre.x + 22, y: centre.y + (isPeek ? 22 : -2)), color: .systemPink) }
        if mood == .hello, !tag.isEmpty, stance != .inside {
            let name = label(tag, size: 9.5, weight: .semibold)
            let width = min(name.size().width, 96)
            context.scoped { faded in
                faded.setAlpha(min(max((time - 0.4) * 4, 0), 1))
                faded.fillRounded(
                    CGRect(x: Self.middle - width / 2 - 6, y: 60, width: width + 12, height: 15), radius: 7.5,
                    with: CGColor(gray: 0, alpha: 0.8)
                )
                faded.write(name, centredAt: CGPoint(x: Self.middle, y: 67.5))
            }
        }
    }

    /// The drops of a sneeze.
    private func spray(_ context: CGContext, _ centre: CGPoint, isPeek: Bool, age: TimeInterval) {
        let part = age / 0.6
        guard part < 1 else { return }
        context.setFillColor(NSColor.white.withAlphaComponent(0.85 * (1 - part)).cgColor)
        for index in 0..<5 {
            let angle = 0.25 + Double(index) * 0.32
            let far = 12 + 16 * (1 - pow(1 - part, 2)) + Double(index % 2) * 3
            let dot = CGPoint(x: centre.x + 4 + cos(angle) * far, y: centre.y + (isPeek ? 8 : 0) + sin(angle) * far * 0.8)
            context.fillEllipse(in: CGRect(x: dot.x - 1.2, y: dot.y - 1.2, width: 2.4, height: 2.4))
        }
    }

    private func rise(_ context: CGContext, _ text: String, from start: CGPoint, color: NSColor) {
        for index in 0..<2 {
            let progress = (time / 2.6 + Double(index) / 2).truncatingRemainder(dividingBy: 1)
            context.scoped { piece in
                piece.setAlpha(min(progress * 5, (1 - progress) * 2.5, 1))
                piece.setShadow(offset: .zero, blur: 2.4, color: CGColor(gray: 0, alpha: 0.5))
                piece.write(
                    label(text, size: 12 * (0.7 + 0.4 * progress), weight: .bold, color: color),
                    centredAt: CGPoint(x: start.x + 3 * sin(progress * 2 * .pi) + 5 * progress, y: start.y - 18 * progress)
                )
            }
        }
    }
}
