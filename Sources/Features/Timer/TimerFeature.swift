import AppKit
import NesosKit
import SwiftUI

public final class TimerFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "timer",
        name: "Timer",
        systemImage: "timer",
        summary: "A countdown set from the island.",
        category: .time,
        tint: .orange,
        enabledByDefault: true
    )

    static let tint = Color.orange
    static let lastMinutes = Setting.feature("timer", "lastMinutes", default: 5)
    static let sound = Setting.feature("timer", "sound", default: "Glass")

    enum Command: Sendable {
        case start(minutes: Int)
        case adjust(seconds: Int)
        case cancel
    }

    private var context: IslandContext?
    private var countdown: Task<Void, Never>?
    private let state = TimerState()

    public init() {}

    public func run(in context: IslandContext) async {
        self.context = context
        await untilCancelled()
        cancel(context: context)
        self.context = nil
    }

    private func perform(_ command: Command) {
        guard let context else { return }
        switch command {
        case .start(let minutes): start(minutes: minutes, context: context)
        case .adjust(let seconds): adjust(by: seconds, context: context)
        case .cancel: cancel(context: context)
        }
    }

    public func makeHomeWidget() -> AnyView? {
        AnyView(TimerPage(state: state) { [weak self] in self?.perform($0) })
    }

    public var pageHeight: CGFloat? { state.end == nil ? nil : CardHeight.rowWithGauge }

    public func makeHomeTiles() -> [HomeTile] {
        [HomeTile(id: "timer", title: String(localized: "Timer"), systemImage: "timer") { [weak self, state] size in
            TimerTile(state: state, size: size) { self?.perform($0) }
        }]
    }

    public var commands: [FeatureCommand] {
        [FeatureCommand(id: "timer.toggle", title: String(localized: "Start or stop the timer"), systemImage: "timer") { [weak self, state] in
            self?.perform(state.end == nil ? .start(minutes: Self.lastMinutes.value) : .cancel)
        }]
    }

    public func makeSettingsView() -> AnyView? {
        AnyView(TimerSettings())
    }

    private func start(minutes: Int, context: IslandContext) {
        countdown?.cancel()
        context.dismiss(Keys.finished)
        Self.lastMinutes.value = minutes

        state.start = .now
        schedule(until: Date.now.addingTimeInterval(TimeInterval(minutes * 60)), context: context)
    }

    private func adjust(by seconds: Int, context: IslandContext) {
        guard let end = state.end else { return }
        let newEnd = max(end.addingTimeInterval(TimeInterval(seconds)), Date.now.addingTimeInterval(10))
        schedule(until: newEnd, context: context)
    }

    private func schedule(until end: Date, context: IslandContext) {
        countdown?.cancel()
        state.end = end
        context.present(running(from: state.start, until: end))
        countdown = Task { [weak self] in
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow))
            guard !Task.isCancelled else { return }
            self?.finish(context: context)
        }
    }

    private func cancel(context: IslandContext) {
        countdown?.cancel()
        countdown = nil
        state.end = nil
        context.dismiss(Keys.running)
    }

    private func finish(context: IslandContext) {
        countdown = nil
        state.end = nil
        Feedback.play(.alert)
        context.dismiss(Keys.running)
        context.present(finished())
        NSSound(named: Self.sound.value)?.play()
    }

    /// From white to the tint.
    private static func blend(_ progress: Double) -> Color {
        let part = min(max(progress, 0), 1)
        let tint = NSColor(tint).usingColorSpace(.sRGB) ?? .orange
        return Color(red: 1 + (tint.redComponent - 1) * part, green: 1 + (tint.greenComponent - 1) * part, blue: 1 + (tint.blueComponent - 1) * part)
    }

    public func makeLockItems() -> [LockItem] {
        guard let end = state.end else { return [] }
        let ring = RingIcon(systemImage: "timer", progress: .countdown(from: state.start, to: end), tint: Self.tint, size: 54)
        return [LockItem(id: descriptor.id, rank: .timer, title: String(localized: "Timer")) {
            TimerBubble(start: state.start, end: end).frame(width: 40, height: 40)
        } card: { [weak self] in
            HStack(spacing: 14) {
                ring
                VStack(alignment: .leading, spacing: 0) {
                    CountdownText(until: end).font(.system(size: 36, weight: .light)).fixedSize()
                    Text("Ends at \(end.formatted(date: .omitted, time: .shortened))").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                }
                Spacer(minLength: 0)
                LockButton(systemImage: "plus", help: "One more minute") { self?.perform(.adjust(seconds: 60)) }
                LockButton(systemImage: "stop.fill", help: "Stop", tint: .red) { self?.perform(.cancel) }
            }
        }]
    }

    private enum Keys {
        static let running = "running"
        static let finished = "finished"
    }

    private func running(from start: Date, until end: Date) -> IslandActivity {
        IslandActivity(key: Keys.running, priority: .normal, accent: Self.tint, compactWidth: 58) {
            RingIcon(systemImage: "timer", progress: .countdown(from: start, to: end), tint: Self.tint)
        } trailing: {
            CountdownText(until: end, isQuiet: true).fixedSize().islandHero("timer.digits")
        } expanded: { [weak self] in
            RunningTimerView(start: start, end: end) { self?.perform($0) }
        }
        .fitted(to: CardHeight.rowWithGauge)
        .hero("timer.digits") { phase in
            CountdownText(until: end)
                .font(.system(size: phase.mix(13, 52), weight: phase.progress < 0.35 ? .semibold : phase.progress < 0.7 ? .regular : .light))
                .fixedSize()
                // White when closed, like every figure there.
                .foregroundStyle(.white)
                .colorMultiply(Self.blend(phase.progress))
        }
        .peek { Text("Ends at \(end.formatted(date: .omitted, time: .shortened))") }
        .bubble { TimerBubble(start: start, end: end) }
        .onStop { [weak self] in self?.perform(.cancel) }
        .mood(.watching(until: end))
    }

    private func finished() -> IslandActivity {
        IslandActivity(
            key: Keys.finished,
            priority: .critical,
            lifetime: .transient(.seconds(6)),
            accent: Self.tint,
            compactWidth: 58
        ) {
            RingingBell(tint: Self.tint)
        } trailing: {
            Text("Done")
        }
        .arriving(with: .wave)
        .mood(.startled)
    }
}

@MainActor
@Observable
final class TimerState {
    var start = Date.now
    var end: Date?
}

private struct TimerTile: View {
    let state: TimerState
    let size: HomeTile.Size
    let send: (TimerFeature.Command) -> Void

    @AppStorage(TimerFeature.lastMinutes.key) private var minutes = TimerFeature.lastMinutes.defaultValue

    var body: some View {
        HStack(spacing: 6) {
            Button {
                Feedback.play(.tick)
                send(state.end == nil ? .start(minutes: minutes) : .cancel)
            } label: {
                TileFace(systemImage: "timer", tint: TimerFeature.tint, title: Text("Timer")) {
                    HStack(spacing: 0) {
                        Group {
                            if let end = state.end {
                                CountdownText(until: end)
                            } else {
                                Text(verbatim: CountdownText.format(minutes * 60))
                            }
                        }
                        .foregroundStyle(TimerFeature.tint)
                        Spacer(minLength: 4)
                        Image(systemName: state.end == nil ? "play.fill" : "stop.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .font(.system(size: size == .small ? 10 : 13, weight: .bold))
                            .foregroundStyle(TimerFeature.tint)
                            .frame(width: size == .small ? 22 : 30, height: size == .small ? 22 : 30)
                            .background(TimerFeature.tint.opacity(0.18), in: .circle)
                    }
                }
            }
            .buttonStyle(PressStyle())
            .help(state.end == nil ? "Start Timer" : "Stop")
            if size == .full {
                Group {
                    if state.end == nil {
                        ForEach([5, 15, 25], id: \.self) { choice in
                            shortcut("\(choice) min") { send(.start(minutes: choice)) }
                        }
                    } else {
                        shortcut("+1 min") { send(.adjust(seconds: 60)) }
                        shortcut("+5 min") { send(.adjust(seconds: 300)) }
                    }
                }
                .padding(.vertical, 10)
            }
        }
        .padding(.trailing, size == .full ? 10 : 0)
    }

    private func shortcut(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button {
            Feedback.play(.tick)
            action()
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 58)
                .frame(maxHeight: .infinity)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: 10, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
    }
}

private struct TimerPage: View {
    let state: TimerState
    let send: (TimerFeature.Command) -> Void

    var body: some View {
        if let end = state.end {
            RunningTimerView(start: state.start, end: end, send: send)
        } else {
            TimerSetupView { send(.start(minutes: $0)) }
        }
    }
}

private struct RunningTimerView: View {
    let start: Date
    let end: Date
    let send: (TimerFeature.Command) -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 14) {
                CapsuleButton(title: "Stop", tint: .red) { send(.cancel) }
                Text("Ends at \(end.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(2)
                Spacer(minLength: 0)
                StepButton(systemImage: "minus") { send(.adjust(seconds: -60)) }
                CountdownText(until: end)
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(TimerFeature.tint)
                    .fixedSize()
                    .islandHero("timer.digits")
                StepButton(systemImage: "plus") { send(.adjust(seconds: 60)) }
            }
            .frame(height: 58)
            TimelineView(.periodic(from: start, by: 1)) { timeline in
                LevelGauge(
                    value: end.timeIntervalSince(timeline.date) / max(end.timeIntervalSince(start), 1), tint: TimerFeature.tint
                )
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct TimerBubble: View {
    let start: Date
    let end: Date

    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { timeline in
            let left = max(end.timeIntervalSince(timeline.date), 0)
            LevelRing(
                value: left / max(end.timeIntervalSince(start), 1),
                tint: TimerFeature.tint,
                lineWidth: 2.5,
                label: left < 60 ? "\(Int(left.rounded(.up)))" : "\(Int((left / 60).rounded(.up)))"
            )
            .padding(4)
        }
    }
}

private struct TimerSetupView: View {
    let start: (Int) -> Void

    @AppStorage(TimerFeature.lastMinutes.key) private var minutes = TimerFeature.lastMinutes.defaultValue

    var body: some View {
        VStack(spacing: 10) {
            TimerRuler(minutes: $minutes, tint: TimerFeature.tint)
            HStack(alignment: .center, spacing: 12) {
                CapsuleButton(title: "Start", tint: TimerFeature.tint) { start(minutes) }
                Spacer()
                StepButton(systemImage: "minus") { minutes = max(minutes - 1, 1) }
                Text(Duration.seconds(minutes * 60).formatted(.time(pattern: .hourMinuteSecond)))
                    .font(.system(size: 44, weight: .light))
                    .monospacedDigit()
                    .foregroundStyle(TimerFeature.tint)
                    .contentTransition(.numericText(value: Double(minutes)))
                    .animation(.snappy, value: minutes)
                    .fixedSize()
                StepButton(systemImage: "plus") { minutes = min(minutes + 1, 180) }
            }
        }
    }
}

private struct StepButton: View {
    let systemImage: String
    let action: () -> Void

    var body: some View {
        RepeatButton {
            action()
            Feedback.play(.tick)
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(TimerFeature.tint)
                .frame(width: 30, height: 30)
                .background(TimerFeature.tint.opacity(0.18), in: .circle)
        }
        .help("Hold to change faster")
    }
}

struct TimerRuler: View {
    @Binding var minutes: Int
    let tint: Color
    var range: ClosedRange<Int> = 1...180

    @State private var position: Int?
    @State private var dragStart: Int?
    @State private var placingUntil = Date.distantPast
    private let tickWidth: CGFloat = 12

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(range, id: \.self) { tick($0) }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, (proxy.size.width - tickWidth) / 2, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $position, anchor: .center)
                .mask {
                    LinearGradient(
                        stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
            }
            .frame(height: 50)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rulerWidth = $0 }
            .gesture(drag)
            Image(systemName: "triangle.fill")
                .font(.system(size: 8))
                .foregroundStyle(tint)
        }
        .onAppear { place(at: minutes) }
        .onChange(of: position) { _, value in
            guard let value, value != minutes else { return }
            if Date.now < placingUntil {
                position = minutes
            } else {
                minutes = value
            }
        }
        .onChange(of: minutes) { _, value in
            Feedback.play(.tick)
            if position != value { place(at: value) }
        }
    }

    private func place(at value: Int) {
        placingUntil = Date.now.addingTimeInterval(0.5)
        position = value
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let start = dragStart ?? minutes
                dragStart = start
                let steps = Int((-value.translation.width / tickWidth).rounded())
                minutes = min(max(start + steps, range.lowerBound), range.upperBound)
            }
            .onEnded { value in
                defer { dragStart = nil }
                guard abs(value.translation.width) < 3, let start = dragStart else { return }
                let center = value.startLocation.x - rulerWidth / 2
                let target = start + Int((center / tickWidth).rounded())
                withAnimation(.snappy) {
                    minutes = min(max(target, range.lowerBound), range.upperBound)
                }
            }
    }

    @State private var rulerWidth: CGFloat = 0

    private func tick(_ value: Int) -> some View {
        let major = value % 5 == 0
        return VStack(spacing: 5) {
            Text("\(value)")
                .font(.system(size: 11, weight: .bold))
                .monospacedDigit()
                .fixedSize()
                .opacity(major ? 1 : 0)
            Capsule()
                .frame(width: 3, height: major ? 28 : 20)
        }
        .frame(width: tickWidth, height: 50, alignment: .bottom)
        .foregroundStyle(tint.opacity(value <= minutes ? 1 : 0.28))
        .id(value)
    }
}

struct CapsuleButton: View {
    let title: LocalizedStringKey
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 20)
                .padding(.vertical, 11)
                .background(tint.opacity(0.18), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

private struct TimerSettings: View {
    @AppStorage(TimerFeature.sound.key) private var sound = TimerFeature.sound.defaultValue

    var body: some View {
        Picker("Sound", selection: $sound) {
            ForEach(["Glass", "Hero", "Ping", "Purr", "Submarine"], id: \.self) { Text($0).tag($0) }
        }
        .onChange(of: sound) { _, name in NSSound(named: name)?.play() }
    }
}
