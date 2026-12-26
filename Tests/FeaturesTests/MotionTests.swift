import AppKit
@testable import FeatureNowPlaying
@testable import NesosKit
@testable import NesosUI
import SwiftUI
import Testing

@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NESOS_MOTION"] != nil))
struct MotionTests {
    static let fps = 30.0
    let output = URL(filePath: ProcessInfo.processInfo.environment["NESOS_MOTION"] ?? "/dev/null")

    @Test func hero() async throws {
        let model = try Self.player()
        try record(duration: HeroScene.duration, name: "hero") { time in
            model.setElapsed(81 + time)
            return HeroScene(time: time, model: model, tint: model.artworkColor ?? .pink)
        }
    }

    @Test func activities() throws {
        try record(duration: ActivitiesScene.duration, name: "activities") { ActivitiesScene(time: $0) }
    }

    @Test func lock() throws {
        let model = try Self.player()
        try record(duration: LockScene.duration, name: "lock", height: LockScene.height) { time in
            model.setElapsed(81 + time)
            return LockScene(time: time, model: model, tint: model.artworkColor ?? .pink)
        }
    }

    private static func player() throws -> NowPlayingModel {
        let model = NowPlayingModel()
        model.apply(NowPlayingSnapshot(
            pid: 0, playing: true, title: "Night Drive", artist: "Ines & Leo", album: nil,
            duration: 214, elapsed: 81, rate: 1, timestamp: Date.now.timeIntervalSince1970,
            artwork: try MotionArtwork.png().base64EncodedString()
        ))
        return model
    }

    private func record(duration: Double, name: String, height: CGFloat = Stage.canvas.height, scene: (Double) -> some View) throws {
        let folder = output.appending(path: name)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for index in 0..<Int(duration * Self.fps) {
            let renderer = ImageRenderer(content: scene(Double(index) / Self.fps)
                .frame(width: Stage.canvas.width, height: height, alignment: .top)
                .clipped()
                .environment(\.colorScheme, .dark))
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            MotionArtwork.write(image, to: folder.appending(path: String(format: "%04d.png", index)))
        }
    }
}

enum Stage {
    static let canvas = CGSize(width: 860, height: 280)
    static let geometry = NotchGeometry(notchSize: CGSize(width: 185, height: 33), hasNotch: true, isFloating: false)
}

enum Motion {
    static func spring(_ t: Double, response: Double, damping: Double) -> Double {
        guard t > 0 else { return 0 }
        let omega = 2 * .pi / response
        if damping >= 1 {
            return 1 - (1 + omega * t) * exp(-omega * t)
        }
        let decay = damping * omega
        let damped = omega * (1 - damping * damping).squareRoot()
        return 1 - exp(-decay * t) * (cos(damped * t) + decay / damped * sin(damped * t))
    }

    static func open(_ t: Double) -> Double { spring(t, response: 0.42, damping: 0.72) }
    static func close(_ t: Double) -> Double { spring(t, response: 0.48, damping: 0.8) }
    static func content(_ t: Double) -> Double { spring(t, response: 0.38, damping: 0.82) }

    static func easeInOut(_ t: Double) -> Double {
        let x = min(max(t, 0), 1)
        return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }

    static func progress(_ time: Double, from start: Double, to end: Double) -> Double {
        min(max((time - start) / (end - start), 0), 1)
    }

    static func mix(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * t }

    static func mix(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint {
        CGPoint(x: mix(a.x, b.x, t), y: mix(a.y, b.y, t))
    }

    static func mix(_ a: CGSize, _ b: CGSize, _ t: Double) -> CGSize {
        CGSize(width: mix(a.width, b.width, t), height: mix(a.height, b.height, t))
    }
}

struct Appear: ViewModifier {
    let amount: Double
    var anchor = UnitPoint.center
    var scale = 0.92

    func body(content: Content) -> some View {
        let clamped = min(max(amount, 0), 1)
        content
            .opacity(clamped)
            .blur(radius: (1 - clamped) * 8)
            .scaleEffect(scale + (1 - scale) * amount, anchor: anchor)
    }
}

struct Desktop: View {
    var body: some View {
        wallpaper
            .frame(width: Stage.canvas.width, height: Stage.canvas.height)
            .overlay(alignment: .top) { menuBar }
            .clipped()
    }

    /// The two colours of the logo, so that the only others are those of what is going on.
    private var wallpaper: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.95), Color(white: 0.84)], startPoint: .top, endPoint: .bottom)
            Circle().fill(.white.opacity(0.5)).frame(width: 420).position(x: 130, y: 300)
            Circle().fill(.black.opacity(0.05)).frame(width: 520).position(x: 760, y: 330)
        }
    }

    private var menuBar: some View {
        HStack(spacing: 18) {
            Text("Notes").fontWeight(.bold)
            Text("File")
            Text("Edit")
            Spacer()
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Text("9:41")
        }
        .font(.system(size: 13))
        .foregroundStyle(.black.opacity(0.85))
        .padding(.horizontal, 20)
        .frame(width: Stage.canvas.width, height: Stage.geometry.notchSize.height)
        .background(.white.opacity(0.35))
    }
}

struct Pointer: View {
    var pressed = false

    var body: some View {
        let arrow = Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: 0, y: 17))
            path.addLine(to: CGPoint(x: 4.2, y: 13.2))
            path.addLine(to: CGPoint(x: 7, y: 19.6))
            path.addLine(to: CGPoint(x: 9.6, y: 18.5))
            path.addLine(to: CGPoint(x: 6.9, y: 12.3))
            path.addLine(to: CGPoint(x: 12.2, y: 12.3))
            path.closeSubpath()
        }
        arrow.fill(.black)
            .overlay(arrow.stroke(.white, style: StrokeStyle(lineWidth: 1.4, lineJoin: .round)))
            .frame(width: 14, height: 21, alignment: .topLeading)
            .scaleEffect(pressed ? 0.88 : 1, anchor: .topLeading)
            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
    }
}

struct EqualizerLoop: View {
    let time: Double
    let tint: Color
    var height: CGFloat = 14
    var period = HeroScene.duration

    private static let cycles: [Double] = [8, 6, 10, 8, 6]
    private static let phases: [Double] = [0, 1.7, 0.6, 2.4, 1.1]

    var body: some View {
        HStack(alignment: .center, spacing: 2.5) {
            ForEach(0..<5, id: \.self) { index in
                Capsule().fill(tint).frame(width: 3, height: bar(index))
            }
        }
        .frame(height: height)
    }

    private func bar(_ index: Int) -> CGFloat {
        let omega = 2 * .pi / period
        let wave = sin(time * omega * Self.cycles[index] + Self.phases[index]) * 0.6
            + sin(time * omega * Self.cycles[(index + 2) % 5] * 0.5) * 0.4
        return 4 + (wave + 1) / 2 * (height - 4)
    }
}

struct IslandFrame<Content: View>: View {
    let size: CGSize
    let bottomRadius: CGFloat
    let shadow: Double
    @ViewBuilder let content: Content

    var body: some View {
        let shape = IslandShape(topRadius: IslandLayout.flare, bottomRadius: bottomRadius, isFloating: false)
        ZStack(alignment: .top) {
            content
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipped()
        .background(shape.fill(.black))
        .clipShape(shape)
        .shadow(color: .black.opacity(0.45 * shadow), radius: 14, y: 6)
        .environment(\.colorScheme, .dark)
    }
}

struct CompactRow<Leading: View, Trailing: View>: View {
    var slot = IslandLayout.compactSlotWidth
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        let geometry = Stage.geometry
        HStack(spacing: 0) {
            leading.frame(width: slot, alignment: .leading)
            Spacer(minLength: geometry.centerGap)
            trailing.frame(width: slot, alignment: .trailing)
        }
        .padding(.horizontal, IslandLayout.compactInset(geometry))
        .frame(width: IslandLayout.size(for: .compact, in: geometry, slotWidth: slot).width, height: geometry.barHeight)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.white)
    }
}

/// The line under the notch, as in the peek of the island.
struct NotchLine<Content: View>: View {
    let amount: Double
    @ViewBuilder let content: Content

    var body: some View {
        content
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white.opacity(0.85))
            .lineLimit(1)
            .fixedSize()
            .frame(height: IslandLayout.peekLineHeight - 4)
            .modifier(Appear(amount: amount, anchor: .top))
            .padding(.top, Stage.geometry.barHeight - 2)
    }
}

struct TimerRing: View {
    let left: Double

    var body: some View {
        LevelRing(value: left / 300, tint: .orange, lineWidth: 2.5, label: "\(Int((left / 60).rounded(.up)))")
    }
}

/// The companion under the edge of the island, as black as it: the logo.
struct Visitor: View {
    let time: Double
    let out: Double
    let look: CGPoint?

    var body: some View {
        Canvas { context, _ in
            context.withCGContext { page in
                CompanionSketch(
                    mood: .hello, time: time, now: .now, isPetted: false, gaze: CompanionGaze(eyes: look), out: out, paint: CompanionColor.black.paint,
                    tag: "", shape: CompanionShape(name: "Ploc")
                ).draw(in: page)
            }
        }
        .frame(width: CompanionFigure.size.width, height: CompanionFigure.size.height)
    }
}

struct ExpandedChrome<Content: View>: View {
    var pages = 1
    @ViewBuilder let content: Content

    var body: some View {
        let geometry = Stage.geometry
        VStack(spacing: 0) {
            Text("Tue 22 Dec")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 26)
                .frame(height: geometry.headerHeight)
            content
                .padding(.horizontal, 26)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 6) {
                ForEach(0..<pages, id: \.self) { index in
                    Capsule()
                        .fill(.white.opacity(index == 0 ? 0.9 : 0.25))
                        .frame(width: index == 0 ? 14 : 6, height: 6)
                }
            }
            .opacity(pages > 1 ? 1 : 0)
            .frame(height: 16)
            .padding(.bottom, 4)
        }
        .foregroundStyle(.white)
        .frame(width: IslandLayout.size(for: .expanded, in: geometry).width,
               height: IslandLayout.size(for: .expanded, in: geometry).height)
    }
}

struct HeroScene: View {
    static let duration = 9.5

    let time: Double
    let model: NowPlayingModel
    let tint: Color

    private let openAt = 1.25
    private let closeAt = 3.45
    private let volumeAt = 4.3
    private let volumeSteps: [Double] = [4.3, 4.5, 4.7, 4.9, 5.1]
    private let volumeEndAt = 6.0
    private let visitAt = 6.6
    private let visitEndAt = 8.7

    private static let musicSlot: CGFloat = 25
    private static let volumeSlot: CGFloat = 56

    var body: some View {
        let t = time
        let geometry = Stage.geometry
        let louder = Motion.content(t - volumeAt) - Motion.content(t - volumeEndAt)
        let slot = Motion.mix(Self.musicSlot, Self.volumeSlot, louder)
        let compact = IslandLayout.size(for: .compact, in: geometry, slotWidth: slot)
        let expanded = IslandLayout.size(for: .expanded, in: geometry)
        let visit = t < visitEndAt ? Motion.spring(t - visitAt, response: 0.62, damping: 0.68) : 1 - Motion.easeInOut(Motion.progress(t, from: visitEndAt, to: visitEndAt + 0.4))

        let opening = Motion.open(t - openAt)
        let closing = Motion.close(t - closeAt)
        let openness = t < closeAt ? opening : 1 - closing
        let size = Motion.mix(compact, expanded, openness)
        let radius = Motion.mix(IslandLayout.bottomRadius(for: .compact, in: geometry),
                                IslandLayout.bottomRadius(for: .expanded, in: geometry), openness)

        let expandedIn = t < closeAt
            ? Motion.content(t - openAt - 0.06)
            : 1 - Motion.progress(t, from: closeAt, to: closeAt + 0.14)
        let compactIn = t < closeAt
            ? 1 - Motion.progress(t, from: openAt, to: openAt + 0.12)
            : Motion.content(t - closeAt - 0.12)

        let volumeIn = t < volumeEndAt ? Motion.content(t - volumeAt) : 1 - Motion.content(t - volumeEndAt)
        let level = volumeLevel(at: t)

        ZStack(alignment: .top) {
            Desktop()
            if visit > 0.001 {
                Visitor(time: t - visitAt, out: visit, look: gaze(at: t))
                    .offset(x: 44, y: geometry.barHeight - CompanionFigure.overlap)
            }
            IslandFrame(size: size, bottomRadius: radius, shadow: min(max(openness, 0), 1)) {
                ZStack(alignment: .top) {
                    CompactRow(slot: Self.musicSlot) {
                        Artwork(model: model, size: 17)
                            .frame(width: 24, height: 24)
                            .background { ProgressOutline(.level((81 + t) / 214), tint: tint, lineWidth: 1.75, cornerRadius: 7) }
                    } trailing: {
                        EqualizerLoop(time: t, tint: tint)
                    }
                    .modifier(Appear(amount: compactIn * (1 - volumeIn)))

                    let volume = IslandActivity.level(value: level, systemImage: symbol(for: level))
                    CompactRow(slot: Self.volumeSlot) { volume.leading } trailing: { volume.trailing }
                        .modifier(Appear(amount: volumeIn))

                    if expandedIn > 0.001 {
                        ExpandedChrome(pages: 3) {
                            MotionPlayer(model: model, tint: tint, time: t)
                        }
                        .modifier(Appear(amount: expandedIn, anchor: .top, scale: 0.96))
                    }
                }
            }
            Pointer(pressed: false)
                .position(pointer(at: t))
                .opacity(t < 0.2 || t > 3.9 ? 0 : 1)
        }
        .frame(width: Stage.canvas.width, height: Stage.canvas.height, alignment: .top)
    }

    /// Out, it looks around: left, right, then at you.
    private func gaze(at t: Double) -> CGPoint {
        let keys: [(Double, CGPoint)] = [(visitAt + 0.6, CGPoint(x: -1, y: 0.1)), (visitAt + 1.1, CGPoint(x: 1, y: 0.1)), (visitAt + 1.6, CGPoint(x: 0, y: 0))]
        return keys.reduce(.zero) { Motion.mix($0, $1.1, Motion.easeInOut(Motion.progress(t, from: $1.0, to: $1.0 + 0.22))) }
    }

    private func pointer(at t: Double) -> CGPoint {
        let offscreen = CGPoint(x: 690, y: 320)
        let hover = CGPoint(x: 442, y: 26)
        let rest = CGPoint(x: 520, y: 150)
        let away = CGPoint(x: 610, y: 330)
        if t < 1.15 { return Motion.mix(offscreen, hover, Motion.easeInOut(Motion.progress(t, from: 0.2, to: 1.15))) }
        if t < 2.9 { return Motion.mix(hover, rest, Motion.easeInOut(Motion.progress(t, from: 1.7, to: 2.6))) }
        return Motion.mix(rest, away, Motion.easeInOut(Motion.progress(t, from: 2.9, to: 3.6)))
    }

    private func volumeLevel(at t: Double) -> Double {
        let presses = volumeSteps.filter { t >= $0 }.count
        let target = 0.5 + Double(max(presses - 1, 0)) * 0.0625
        guard let last = volumeSteps.last(where: { t >= $0 }) else { return 0.5 }
        let previous = presses > 1 ? target - 0.0625 : target
        return previous + (target - previous) * min(Motion.content(t - last), 1.05)
    }

    private func symbol(for level: Double) -> String {
        switch level {
        case ..<0.34: "speaker.wave.1.fill"
        case ..<0.67: "speaker.wave.2.fill"
        default: "speaker.wave.3.fill"
        }
    }
}

struct ActivitiesScene: View {
    static let duration = 10.5

    let time: Double

    private enum Slot {
        static let timer: CGFloat = 30
        static let message: CGFloat = 22
        static let export: CGFloat = 36
        static let call: CGFloat = 34
    }

    private let messageAt = 1.3
    private let messageEndAt = 3.9
    private let exportAt = 4.5
    private let exportSettlesAt = 6.3
    private let exportEndAt = 7.6
    private let callAt = 8.0
    private let muteAt = 8.8
    private let callEndAt = 9.8

    var body: some View {
        let t = time
        let geometry = Stage.geometry
        let slot = slotWidth(at: t)
        let messageLine = Motion.open(t - messageAt - 0.05) - Motion.close(t - messageEndAt)
        let exportLine = Motion.open(t - exportAt - 0.05) - Motion.close(t - exportSettlesAt)
        let compact = IslandLayout.size(for: .compact, in: geometry, slotWidth: slot)
        let line = IslandLayout.size(for: .peek, in: geometry, slotWidth: slot, peek: .line(messageLine > exportLine ? 262 : 120))
        let down = max(messageLine, exportLine)
        let size = Motion.mix(compact, line, down)
        let radius = Motion.mix(IslandLayout.bottomRadius(for: .compact, in: geometry), IslandLayout.bottomRadius(for: .peek, in: geometry), down)

        let timer = max(presence(t, from: -10, to: messageAt), presence(t, from: messageEndAt, to: exportAt), presence(t, from: callEndAt, to: 99))
        let message = presence(t, from: messageAt, to: messageEndAt)
        let export = presence(t, from: exportAt, to: exportEndAt)
        let call = presence(t, from: callAt, to: callEndAt)
        let bubble = min(max(message, export, call, t > exportEndAt && t < callAt ? 1 : 0), 1.1)
        let exported = 0.12 + 0.88 * Motion.easeInOut(Motion.progress(t, from: exportAt + 0.2, to: exportEndAt - 0.35))
        let muted = t >= muteAt
        let left = 252 - t

        ZStack(alignment: .top) {
            Desktop()
            IslandFrame(size: size, bottomRadius: radius, shadow: min(max(down, 0), 1) * 0.6) {
                ZStack(alignment: .top) {
                    CompactRow(slot: Slot.timer) {
                        RingIcon(systemImage: "timer", progress: .level(left / 300), tint: .orange)
                    } trailing: {
                        Text(Duration.seconds(left.rounded(.up)).formatted(.time(pattern: .minuteSecond))).monospacedDigit().fixedSize()
                    }
                    .modifier(Appear(amount: timer))

                    CompactRow(slot: Slot.message) {
                        ChatIcon(size: 20)
                    } trailing: {
                        Image(systemName: "message.fill").foregroundStyle(.green)
                    }
                    .modifier(Appear(amount: message))
                    NotchLine(amount: min(message, messageLine)) {
                        HStack(spacing: 6) {
                            Text("Zoe").fontWeight(.semibold).foregroundStyle(.white)
                            Text("Dinner at 8? I booked the place by the river")
                        }
                    }

                    CompactRow(slot: Slot.export) {
                        RingIcon(systemImage: "film", progress: .level(exported), tint: .blue)
                    } trailing: {
                        Text(verbatim: "\(Int(exported * 100))%").monospacedDigit().fixedSize()
                    }
                    .modifier(Appear(amount: export))
                    NotchLine(amount: min(export, exportLine)) { Text("Holiday film") }

                    CompactRow(slot: Slot.call) {
                        HStack(spacing: 5) {
                            Image(systemName: "phone.fill").foregroundStyle(.green)
                            Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(muted ? .red : .green)
                                .scaleEffect(1 + 0.35 * pulse(t - muteAt))
                        }
                        .fixedSize()
                    } trailing: {
                        Text(Duration.seconds(max(t - callAt, 0) + 42).formatted(.time(pattern: .minuteSecond))).monospacedDigit().fixedSize()
                    }
                    .modifier(Appear(amount: call))
                }
            }
            .overlay(alignment: .topTrailing) {
                TimerRing(left: left)
                    .padding(4)
                    .frame(width: IslandLayout.bubbleSize, height: IslandLayout.bubbleSize)
                    .background(Circle().fill(.black))
                    .scaleEffect(0.3 + 0.7 * bubble)
                    .offset(x: IslandLayout.bubbleSize + IslandLayout.bubbleGap,
                            y: (geometry.barHeight - IslandLayout.bubbleSize) / 2)
                    .opacity(min(max(bubble, 0), 1))
            }
        }
        .frame(width: Stage.canvas.width, height: Stage.canvas.height, alignment: .top)
    }

    private func presence(_ t: Double, from start: Double, to end: Double) -> Double {
        let enter = start < 0 ? 1 : Motion.content(t - start)
        let leave = 1 - Motion.progress(t, from: end, to: end + 0.14)
        return min(enter, leave)
    }

    private func slotWidth(at t: Double) -> CGFloat {
        let keys: [(Double, CGFloat)] = [
            (messageAt, Slot.message), (messageEndAt, Slot.timer), (exportAt, Slot.export), (callAt, Slot.call), (callEndAt, Slot.timer),
        ]
        return keys.reduce(Slot.timer) { t >= $1.0 ? Motion.mix($0, $1.1, Motion.content(t - $1.0)) : $0 }
    }

    private func pulse(_ t: Double) -> Double {
        guard t > 0 else { return 0 }
        return sin(min(t / 0.3, 1) * .pi)
    }
}

/// The lock screen, with a card and what waits beside it.
struct LockScene: View {
    static let duration = 7.5
    static let height: CGFloat = 400

    let time: Double
    let model: NowPlayingModel
    let tint: Color

    private let musicAt = 2.4
    private let timerAt = 5.6
    private static let gap: CGFloat = 8
    private static let cardTop: CGFloat = 222

    var body: some View {
        let t = time
        let music = Motion.content(t - musicAt) - Motion.content(t - timerAt)
        let left = 712 - t
        ZStack(alignment: .top) {
            wallpaper
            VStack(spacing: -4) {
                Text("Tuesday 22 December").font(.system(size: 17, weight: .semibold))
                Text("9:41").font(.system(size: 92, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(.white.opacity(0.9))
            .padding(.top, 62)
            IslandFrame(
                size: IslandLayout.size(for: .compact, in: Stage.geometry, slotWidth: 38),
                bottomRadius: IslandLayout.bottomRadius(for: .compact, in: Stage.geometry), shadow: 0
            ) {
                CompactRow(slot: 38) {
                    RingIcon(systemImage: "timer", progress: .level(left / 1200), tint: .orange)
                } trailing: {
                    Text(Duration.seconds(left.rounded(.up)).formatted(.time(pattern: .minuteSecond))).monospacedDigit().fixedSize()
                }
            }
            wallpaper.blur(radius: 26).mask(alignment: .topLeading) { panes }

            HStack(spacing: Self.gap) {
                ZStack {
                    timerCard(left: left).modifier(Appear(amount: 1 - music, scale: 0.95))
                    LockPlayer(model: model, tint: tint, send: { _ in }).modifier(Appear(amount: music, scale: 0.95))
                }
                .padding(.horizontal, 18)
                .frame(width: LockItem.cardSize.width, height: LockItem.cardSize.height)
                .background { Glass(cornerRadius: 28) }
                VStack(spacing: Self.gap) {
                    ZStack {
                        Artwork(model: model, size: 34).modifier(Appear(amount: 1 - music, scale: 0.6))
                        LevelRing(value: left / 1200, tint: .orange, lineWidth: 2.5, label: "12").frame(width: 32, height: 32)
                            .modifier(Appear(amount: music, scale: 0.6))
                    }
                    .frame(width: LockItem.glyphSize, height: LockItem.glyphSize)
                    .background { Glass(cornerRadius: LockItem.glyphSize / 2) }
                    .scaleEffect(1 - 0.08 * (press(t - musicAt) + press(t - timerAt)))
                    Image(systemName: "calendar").font(.system(size: 19, weight: .medium)).foregroundStyle(.red)
                        .frame(width: LockItem.glyphSize, height: LockItem.glyphSize)
                        .background { Glass(cornerRadius: LockItem.glyphSize / 2) }
                }
            }
            .foregroundStyle(.white)
            .padding(.top, Self.cardTop)

            Text("Enter Password")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                .frame(width: 170, height: 28)
                .background(.white.opacity(0.14), in: .capsule)
                .padding(.top, 350)
            Pointer(pressed: press(t - musicAt) + press(t - timerAt) > 0.3)
                .position(pointer(at: t))
                .opacity(t < 1.2 || t > 6.9 ? 0 : 1)
        }
        .frame(width: Stage.canvas.width, height: Self.height, alignment: .top)
    }

    /// Where the glass is: what is behind it is blurred.
    private var panes: some View {
        let size = LockItem.cardSize, glyph = LockItem.glyphSize
        let left = (Stage.canvas.width - size.width - Self.gap - glyph) / 2
        return Path { path in
            path.addRoundedRect(in: CGRect(origin: CGPoint(x: left, y: Self.cardTop), size: size), cornerSize: CGSize(width: 28, height: 28), style: .continuous)
            for row in [0, glyph + Self.gap] {
                path.addEllipse(in: CGRect(x: left + size.width + Self.gap, y: Self.cardTop + row, width: glyph, height: glyph))
            }
        }
    }

    private var wallpaper: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.2), Color(white: 0.08)], startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(white: 0.36)).frame(width: 460).position(x: 610, y: 330)
            Circle().fill(Color(white: 0.27)).frame(width: 380).position(x: 210, y: 390)
        }
        .frame(width: Stage.canvas.width, height: Self.height)
    }

    private func timerCard(left: Double) -> some View {
        HStack(spacing: 14) {
            RingIcon(systemImage: "timer", progress: .level(left / 1200), tint: .orange, size: 54)
            VStack(alignment: .leading, spacing: 0) {
                Text(Duration.seconds(left.rounded(.up)).formatted(.time(pattern: .minuteSecond))).font(.system(size: 36, weight: .light)).monospacedDigit()
                Text("Ends at 9:53").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
            }
            Spacer(minLength: 0)
            LockButton(systemImage: "plus", help: "One more minute") {}
            LockButton(systemImage: "stop.fill", help: "Stop", tint: .red) {}
        }
    }

    private func press(_ t: Double) -> Double {
        t > -0.1 && t < 0.2 ? sin((t + 0.1) / 0.3 * .pi) : 0
    }

    private func pointer(at t: Double) -> CGPoint {
        let glyph = CGPoint(x: 632, y: 254)
        let away = CGPoint(x: 700, y: 300)
        if t < 3.2 { return Motion.mix(CGPoint(x: 780, y: 430), glyph, Motion.easeInOut(Motion.progress(t, from: 1.2, to: 2.2))) }
        if t < 6 { return Motion.mix(Motion.mix(glyph, away, Motion.easeInOut(Motion.progress(t, from: 3.2, to: 3.9))), glyph, Motion.easeInOut(Motion.progress(t, from: 4.8, to: 5.4))) }
        return Motion.mix(glyph, CGPoint(x: 780, y: 430), Motion.easeInOut(Motion.progress(t, from: 6.1, to: 6.9)))
    }
}

/// The glass of macOS is not drawn outside a window: this looks like it on a dark wallpaper.
private struct Glass: View {
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape.fill(LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

struct ChatIcon: View {
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.4, green: 0.9, blue: 0.45), Color(red: 0.1, green: 0.7, blue: 0.3)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay {
                Image(systemName: "bubble.fill")
                    .font(.system(size: size * 0.5))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
    }
}

struct MotionPlayer: View {
    let model: NowPlayingModel
    let tint: Color
    let time: Double

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Artwork(model: model, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.title ?? "").font(.system(size: 16, weight: .semibold))
                    Text(model.artist ?? "").font(.system(size: 14)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                EqualizerLoop(time: time, tint: tint, height: 22)
            }
            Timeline(model: model, tint: tint, seek: { _ in })
            HStack {
                Image(systemName: "airplay.audio")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                Spacer()
                TransportControls(model: model, send: { _ in })
                Spacer()
                Image(systemName: "arrow.up.forward.app")
                    .frame(width: 28, height: 28)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

enum MotionArtwork {
    static func png() throws -> Data {
        let image = NSImage(size: CGSize(width: 300, height: 300), flipped: false) { rect in
            NSGradient(colors: [NSColor(red: 1, green: 0.42, blue: 0.55, alpha: 1), NSColor(red: 0.45, green: 0.3, blue: 1, alpha: 1)])!
                .draw(in: rect, angle: -45)
            NSColor(white: 1, alpha: 0.9).setFill()
            NSBezierPath(ovalIn: CGRect(x: 95, y: 120, width: 110, height: 110)).fill()
            NSColor(white: 0, alpha: 0.25).setFill()
            NSBezierPath(rect: CGRect(x: 0, y: 0, width: 300, height: 90)).fill()
            return true
        }
        let rep = NSBitmapImageRep(data: try #require(image.tiffRepresentation))
        return try #require(rep?.representation(using: .png, properties: [:]))
    }

    nonisolated static func write(_ image: CGImage, to url: URL) {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }
}
