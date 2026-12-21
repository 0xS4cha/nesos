import AppKit
@testable import FeatureNowPlaying
import NesosKit
@testable import NesosUI
import SwiftUI
import Testing

@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NESOS_MOTION"] != nil))
struct MotionTests {
    static let fps = 30.0
    let output = URL(filePath: ProcessInfo.processInfo.environment["NESOS_MOTION"] ?? "/dev/null")

    @Test func hero() async throws {
        let model = NowPlayingModel()
        model.apply(NowPlayingSnapshot(
            pid: 0, playing: true, title: "Night Drive", artist: "Ines & Leo", album: nil,
            duration: 214, elapsed: 81, rate: 1, timestamp: Date.now.timeIntervalSince1970,
            artwork: try MotionArtwork.png().base64EncodedString()
        ))
        let tint = model.artworkColor ?? .pink
        try record(duration: HeroScene.duration, name: "hero") { time in
            model.setElapsed(81 + time)
            return HeroScene(time: time, model: model, tint: tint)
        }
    }

    @Test func activities() throws {
        try record(duration: ActivitiesScene.duration, name: "activities") { time in
            ActivitiesScene(time: time)
        }
    }

    private func record(duration: Double, name: String, scene: (Double) -> some View) throws {
        let folder = output.appending(path: name)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for index in 0..<Int(duration * Self.fps) {
            let renderer = ImageRenderer(content: scene(Double(index) / Self.fps)
                .frame(width: Stage.canvas.width, height: Stage.canvas.height, alignment: .top)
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

    private var wallpaper: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.1, green: 0.08, blue: 0.2), Color(red: 0.05, green: 0.04, blue: 0.1)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Color(red: 0.45, green: 0.22, blue: 0.95).opacity(0.55), .clear],
                center: UnitPoint(x: 0.12, y: 0.75), startRadius: 0, endRadius: 360
            )
            RadialGradient(
                colors: [Color(red: 1, green: 0.35, blue: 0.6).opacity(0.42), .clear],
                center: UnitPoint(x: 0.9, y: 1), startRadius: 0, endRadius: 340
            )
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
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, 20)
        .frame(width: Stage.canvas.width, height: Stage.geometry.notchSize.height)
        .background(.black.opacity(0.18))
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
    static let duration = 7.5

    let time: Double
    let model: NowPlayingModel
    let tint: Color

    private let openAt = 1.25
    private let closeAt = 3.45
    private let volumeAt = 4.3
    private let volumeSteps: [Double] = [4.3, 4.55, 4.8, 5.05, 5.3]
    private let volumeEndAt = 6.55

    var body: some View {
        let t = time
        let geometry = Stage.geometry
        let compact = IslandLayout.size(for: .compact, in: geometry)
        let expanded = IslandLayout.size(for: .expanded, in: geometry)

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
            IslandFrame(size: size, bottomRadius: radius, shadow: min(max(openness, 0), 1)) {
                ZStack(alignment: .top) {
                    CompactRow {
                        Artwork(model: model, size: 22)
                    } trailing: {
                        EqualizerLoop(time: t, tint: tint)
                    }
                    .modifier(Appear(amount: compactIn * (1 - volumeIn)))

                    let volume = IslandActivity.level(value: level, systemImage: symbol(for: level))
                    CompactRow { volume.leading } trailing: { volume.trailing }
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
    static let duration = 8.0

    let time: Double

    private enum Slot {
        static let timer: CGFloat = 58
        static let message: CGFloat = 130
        static let call: CGFloat = 64
    }

    private let messageAt = 1.5
    private let openAt = 2.75
    private let closeAt = 4.25
    private let messageEndAt = 4.9
    private let callAt = 5.5
    private let muteAt = 6.4
    private let callEndAt = 7.3

    var body: some View {
        let t = time
        let geometry = Stage.geometry
        let slot = slotWidth(at: t)
        let compact = IslandLayout.size(for: .compact, in: geometry, slotWidth: slot)
        let expanded = IslandLayout.size(for: .expanded, in: geometry, slotWidth: slot)
        let openness = t < closeAt ? Motion.open(t - openAt) : 1 - Motion.close(t - closeAt)
        let size = Motion.mix(compact, expanded, openness)
        let radius = Motion.mix(IslandLayout.bottomRadius(for: .compact, in: geometry),
                                IslandLayout.bottomRadius(for: .expanded, in: geometry), openness)
        let compactShown = t < closeAt
            ? 1 - Motion.progress(t, from: openAt, to: openAt + 0.12)
            : Motion.content(t - closeAt - 0.12)
        let cardShown = t < closeAt
            ? Motion.content(t - openAt - 0.06)
            : 1 - Motion.progress(t, from: closeAt, to: closeAt + 0.14)

        let timer = max(presence(t, from: -10, to: messageAt), presence(t, from: messageEndAt, to: callAt), presence(t, from: callEndAt, to: 99))
        let message = presence(t, from: messageAt, to: messageEndAt)
        let call = presence(t, from: callAt, to: callEndAt)
        let bubble = max(message, call) * min(max(compactShown, 0), 1)
        let muted = t >= muteAt

        ZStack(alignment: .top) {
            Desktop()
            IslandFrame(size: size, bottomRadius: radius, shadow: min(max(openness, 0), 1)) {
                ZStack(alignment: .top) {
                    CompactRow(slot: Slot.timer) {
                        Image(systemName: "timer").foregroundStyle(.orange)
                    } trailing: {
                        Text(countdown(at: t)).foregroundStyle(.orange).monospacedDigit()
                    }
                    .modifier(Appear(amount: timer * compactShown))

                    CompactRow(slot: Slot.message) {
                        HStack(spacing: 6) {
                            ChatIcon(size: 18)
                            Text("Zoe")
                        }
                    } trailing: {
                        Image(systemName: "message.fill").foregroundStyle(.green)
                    }
                    .modifier(Appear(amount: message * compactShown))

                    CompactRow(slot: Slot.call) {
                        HStack(spacing: 5) {
                            Image(systemName: "phone.fill").foregroundStyle(.green)
                            Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(muted ? .red : .green)
                                .scaleEffect(1 + 0.35 * pulse(t - muteAt))
                        }
                    } trailing: {
                        Text(Duration.seconds(max(t - callAt, 0) + 42).formatted(.time(pattern: .minuteSecond)))
                            .foregroundStyle(.green)
                            .monospacedDigit()
                    }
                    .modifier(Appear(amount: call))

                    if cardShown > 0.001 {
                        ExpandedChrome {
                            HStack(alignment: .top, spacing: 14) {
                                ChatIcon(size: 44)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Zoe").font(.system(size: 15, weight: .semibold))
                                    Text("Dinner at 8? I booked the little place by the river, they kept the table by the window.")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.white.opacity(0.85))
                                        .lineLimit(3)
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        }
                        .modifier(Appear(amount: cardShown, anchor: .top, scale: 0.96))
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: "timer")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.orange)
                    .frame(width: IslandLayout.bubbleSize, height: IslandLayout.bubbleSize)
                    .background(Circle().fill(.black))
                    .overlay(Circle().strokeBorder(.orange.opacity(0.6), lineWidth: 1))
                    .scaleEffect(0.3 + 0.7 * bubble)
                    .offset(x: IslandLayout.bubbleSize + IslandLayout.bubbleGap,
                            y: (geometry.barHeight - IslandLayout.bubbleSize) / 2)
                    .opacity(min(max(bubble, 0), 1))
            }
            Pointer()
                .position(pointer(at: t))
                .opacity(t < 1.9 || t > 4.8 ? 0 : 1)
        }
        .frame(width: Stage.canvas.width, height: Stage.canvas.height, alignment: .top)
    }

    private func presence(_ t: Double, from start: Double, to end: Double) -> Double {
        let enter = start < 0 ? 1 : Motion.content(t - start)
        let leave = 1 - Motion.progress(t, from: end, to: end + 0.14)
        return min(enter, leave)
    }

    private func slotWidth(at t: Double) -> CGFloat {
        let keys: [(Double, CGFloat)] = [(messageAt, Slot.message), (messageEndAt, Slot.timer), (callAt, Slot.call), (callEndAt, Slot.timer)]
        var value = Slot.timer
        for (start, target) in keys where t >= start {
            value = Motion.mix(value, target, Motion.content(t - start))
        }
        return value
    }

    private func pulse(_ t: Double) -> Double {
        guard t > 0 else { return 0 }
        return sin(min(t / 0.3, 1) * .pi)
    }

    private func countdown(at t: Double) -> String {
        Duration.seconds(252 - Int(t)).formatted(.time(pattern: .minuteSecond))
    }

    private func pointer(at t: Double) -> CGPoint {
        let offscreen = CGPoint(x: 690, y: 320)
        let hover = CGPoint(x: 448, y: 24)
        let rest = CGPoint(x: 550, y: 140)
        let away = CGPoint(x: 650, y: 330)
        if t < 2.65 { return Motion.mix(offscreen, hover, Motion.easeInOut(Motion.progress(t, from: 1.9, to: 2.65))) }
        if t < 3.9 { return Motion.mix(hover, rest, Motion.easeInOut(Motion.progress(t, from: 3.0, to: 3.7))) }
        return Motion.mix(rest, away, Motion.easeInOut(Motion.progress(t, from: 4.0, to: 4.7)))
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
