import AppKit
import NesosKit
import SwiftUI

public final class TimerFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "timer",
        name: "Timer",
        systemImage: "timer",
        summary: "Countdowns set from the island, several at once, each with its name.",
        category: .time,
        tint: .orange,
        enabledByDefault: true
    )

    static let tint = Color.orange
    static let lastMinutes = Setting.feature("timer", "lastMinutes", default: 5)
    static let sound = Setting.feature("timer", "sound", default: "Glass")

    enum Command: Sendable {
        case start(minutes: Int, name: String = "")
        case adjust(RunningTimer.ID, seconds: Int)
        case cancel(RunningTimer.ID)
    }

    static let maximum = 10

    private var context: IslandContext?
    private var countdowns: [RunningTimer.ID: Task<Void, Never>] = [:]
    /// The timers on the island, the last to end first.
    private var presented: [RunningTimer.ID] = []
    private var finished: [String] = []
    let state = TimerState()

    public init() {}

    public func run(in context: IslandContext) async {
        self.context = context
        await untilCancelled()
        state.timers.forEach { cancel($0.id, context: context) }
        self.context = nil
    }

    func perform(_ command: Command) {
        guard let context else { return }
        switch command {
        case .start(let minutes, let name): start(minutes: minutes, name: name, context: context)
        case .adjust(let id, let seconds): adjust(id, by: seconds, context: context)
        case .cancel(let id): cancel(id, context: context)
        }
    }

    public func makeHomeWidget() -> AnyView? {
        AnyView(TimerPage(state: state) { [weak self] in self?.perform($0) })
    }

    public var pageHeight: CGFloat? { state.pageHeight }

    public func makeHomeTiles() -> [HomeTile] {
        [HomeTile(id: "timer", title: String(localized: "Timer"), systemImage: "timer") { [weak self, state] size in
            TimerTile(state: state, size: size) { self?.perform($0) }
        }]
    }

    public var commands: [FeatureCommand] {
        [FeatureCommand(id: "timer.toggle", title: String(localized: "Start or stop the timer"), systemImage: "timer") { [weak self, state] in
            self?.perform(state.first.map { .cancel($0.id) } ?? .start(minutes: Self.lastMinutes.value))
        }]
    }

    public var settingsTexts: [LocalizedStringResource] { ["Sound"] }

    public func makeSettingsView() -> AnyView? {
        AnyView(TimerSettings())
    }

    private func start(minutes: Int, name: String, context: IslandContext) {
        guard state.timers.count < Self.maximum else { return }
        finished.forEach(context.dismiss)
        finished = []
        Self.lastMinutes.value = minutes
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        let timer = RunningTimer(name: name, start: .now, end: Date.now.addingTimeInterval(TimeInterval(minutes * 60)))
        state.isAdding = false
        state.put(timer)
        follow(timer, context: context)
    }

    private func adjust(_ id: RunningTimer.ID, by seconds: Int, context: IslandContext) {
        guard var timer = state.timers.first(where: { $0.id == id }) else { return }
        timer.end = max(timer.end.addingTimeInterval(TimeInterval(seconds)), Date.now.addingTimeInterval(10))
        state.put(timer)
        follow(timer, context: context)
    }

    private func follow(_ timer: RunningTimer, context: IslandContext) {
        countdowns[timer.id]?.cancel()
        show(context: context)
        countdowns[timer.id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timer.end.timeIntervalSinceNow))
            guard !Task.isCancelled else { return }
            self?.finish(timer, context: context)
        }
    }

    /// The first to end holds the notch and the next one the bubble: what is presented last comes first.
    private func show(context: IslandContext) {
        let order = state.timers.reversed().map(\.id)
        if order != presented { presented.forEach { context.dismiss(Self.key($0)) } }
        presented = order
        for timer in state.timers.reversed() { context.present(running(timer)) }
    }

    private func cancel(_ id: RunningTimer.ID, context: IslandContext) {
        countdowns.removeValue(forKey: id)?.cancel()
        state.remove(id)
        show(context: context)
    }

    private func finish(_ timer: RunningTimer, context: IslandContext) {
        cancel(timer.id, context: context)
        Feedback.play(.alert)
        let end = ended(timer)
        finished.append(end.key)
        context.present(end)
        NSSound(named: Self.sound.value)?.play()
    }

    private static func key(_ id: RunningTimer.ID) -> String { "running.\(id)" }

    /// From white to the tint.
    private static func blend(_ progress: Double) -> Color {
        let part = min(max(progress, 0), 1)
        let tint = NSColor(tint).usingColorSpace(.sRGB) ?? .orange
        return Color(red: 1 + (tint.redComponent - 1) * part, green: 1 + (tint.greenComponent - 1) * part, blue: 1 + (tint.blueComponent - 1) * part)
    }

    public func makeLockItems() -> [LockItem] {
        guard let timer = state.first else { return [] }
        let (start, end) = (timer.start, timer.end)
        let ring = RingIcon(systemImage: "timer", progress: .countdown(from: start, to: end), tint: Self.tint, size: 54)
        return [LockItem(id: descriptor.id, rank: .timer, title: timer.title) {
            TimerBubble(start: start, end: end).frame(width: 40, height: 40)
        } card: { [weak self] in
            HStack(spacing: 14) {
                ring
                VStack(alignment: .leading, spacing: 0) {
                    CountdownText(until: end).font(.system(size: 36, weight: .light)).fixedSize()
                    timer.line.font(.system(size: 12)).foregroundStyle(.ink(.soft)).lineLimit(1)
                }
                Spacer(minLength: 0)
                LockButton(systemImage: "plus", help: "One more minute") { self?.perform(.adjust(timer.id, seconds: 60)) }
                LockButton(systemImage: "stop.fill", help: "Stop", tint: .red) { self?.perform(.cancel(timer.id)) }
            }
        }]
    }

    private func running(_ timer: RunningTimer) -> IslandActivity {
        let (start, end) = (timer.start, timer.end)
        let activity = IslandActivity(key: Self.key(timer.id), priority: .normal, accent: Self.tint, compactWidth: 58) {
            RingIcon(systemImage: "timer", progress: .countdown(from: start, to: end), tint: Self.tint)
        } trailing: {
            CountdownText(until: end, isQuiet: true).fixedSize().islandHero("timer.digits")
        } expanded: { [weak self, state] in
            TimerPage(state: state) { self?.perform($0) }
        }
        .fitted(to: self.state.pageHeight)
        .peek { timer.line }
        .bubble { TimerBubble(start: start, end: end) }
        .onStop { [weak self] in self?.perform(.cancel(timer.id)) }
        .mood(timer.id == state.first?.id ? .watching(until: end) : nil)
        // In a list, the digits have no large place to travel to.
        guard state.timers.count == 1 else { return activity }
        return activity.hero("timer.digits") { phase in
            CountdownText(until: end)
                .font(.system(size: phase.mix(13, 52), weight: phase.progress < 0.35 ? .semibold : phase.progress < 0.7 ? .regular : .light))
                .fixedSize()
                // White when closed, like every figure there.
                .foregroundStyle(.white)
                .colorMultiply(Self.blend(phase.progress))
        }
    }

    private func ended(_ timer: RunningTimer) -> IslandActivity {
        IslandActivity(
            key: "finished.\(timer.id)",
            priority: .critical,
            lifetime: .transient(.seconds(6)),
            accent: Self.tint,
            compactWidth: timer.name.isEmpty ? 58 : 110
        ) {
            RingingBell(tint: Self.tint)
        } trailing: {
            if timer.name.isEmpty { Text("Done") } else { Text(verbatim: timer.name).truncationMode(.tail) }
        }
        .arriving(with: .wave)
        .mood(.startled)
    }
}

nonisolated struct RunningTimer: Identifiable, Equatable, Sendable {
    let id = UUID()
    let name: String
    let start: Date
    var end: Date

    var title: String { name.isEmpty ? String(localized: "Timer") : name }

    /// Its name, if it has one, and when it ends.
    @MainActor
    var line: Text {
        let ending = Text("Ends at \(end.formatted(date: .omitted, time: .shortened))")
        return name.isEmpty ? ending : Text(verbatim: name).fontWeight(.semibold) + Text(verbatim: " · ") + ending
    }
}

@MainActor
@Observable
final class TimerState {
    /// The first to end comes first.
    private(set) var timers: [RunningTimer] = []
    /// The page sets one more timer while others run.
    var isAdding = false

    var first: RunningTimer? { timers.first }
    var canAdd: Bool { timers.count < TimerFeature.maximum }

    var pageHeight: CGFloat? {
        guard !timers.isEmpty, !isAdding else { return nil }
        guard timers.count > 1 else { return CardHeight.rowWithGauge }
        return CardHeight.list(timers.count, rowHeight: TimerList.rowHeight, spacing: TimerList.spacing, padding: 4)
            + (canAdd ? TimerList.addHeight : 0)
    }

    func put(_ timer: RunningTimer) {
        timers.removeAll { $0.id == timer.id }
        timers.insert(timer, at: timers.firstIndex { $0.end > timer.end } ?? timers.count)
    }

    func remove(_ id: RunningTimer.ID) {
        timers.removeAll { $0.id == id }
        if timers.isEmpty { isAdding = false }
    }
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
                send(state.first.map { .cancel($0.id) } ?? .start(minutes: minutes))
            } label: {
                TileFace(systemImage: "timer", tint: TimerFeature.tint, title: Text(verbatim: title)) {
                    HStack(spacing: 0) {
                        Group {
                            if let end = state.first?.end {
                                CountdownText(until: end)
                            } else {
                                Text(verbatim: CountdownText.format(minutes * 60))
                            }
                        }
                        .foregroundStyle(TimerFeature.tint)
                        Spacer(minLength: 4)
                        Image(systemName: state.first == nil ? "play.fill" : "stop.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .font(.system(size: size == .small ? 10 : 13, weight: .bold))
                            .foregroundStyle(TimerFeature.tint)
                            .frame(width: size == .small ? 22 : 30, height: size == .small ? 22 : 30)
                            .background(TimerFeature.tint.opacity(0.18), in: .circle)
                    }
                }
            }
            .buttonStyle(PressStyle())
            .help(state.first == nil ? "Start Timer" : "Stop")
            if size == .full {
                Group {
                    if let id = state.first?.id {
                        shortcut("+1 min") { send(.adjust(id, seconds: 60)) }
                        shortcut("+5 min") { send(.adjust(id, seconds: 300)) }
                    } else {
                        ForEach([5, 15, 25], id: \.self) { choice in
                            shortcut("\(choice) min") { send(.start(minutes: choice)) }
                        }
                    }
                }
                .padding(.vertical, 10)
            }
        }
        .padding(.trailing, size == .full ? 10 : 0)
    }

    /// The first timer to end, and how many more run.
    private var title: String {
        guard let first = state.first else { return String(localized: "Timer") }
        return state.timers.count > 1 ? "\(first.title) +\(state.timers.count - 1)" : first.title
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
                .background(.surface(.card), in: .rect(cornerRadius: Corner.row, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
    }
}

private struct TimerPage: View {
    let state: TimerState
    let send: (TimerFeature.Command) -> Void

    var body: some View {
        if state.timers.isEmpty || state.isAdding {
            TimerSetupView(cancel: state.timers.isEmpty ? nil : { state.isAdding = false }) { send(.start(minutes: $0, name: $1)) }
                .onDisappear { state.isAdding = false }
        } else if state.timers.count == 1 {
            RunningTimerView(timer: state.timers[0], add: { state.isAdding = true }, send: send)
        } else {
            TimerList(state: state, send: send)
        }
    }
}

private struct AddTimerButton: View {
    let action: () -> Void

    var body: some View {
        Button {
            Feedback.play(.tick)
            action()
        } label: {
            Label("Add a timer", systemImage: "plus")
                .labelStyle(.titleAndIcon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(TimerFeature.tint)
                .lineLimit(1)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
    }
}

private struct TimerList: View {
    static let rowHeight: CGFloat = 38
    static let spacing: CGFloat = 4
    static let addHeight: CGFloat = 26

    let state: TimerState
    let send: (TimerFeature.Command) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: Self.spacing) {
                    ForEach(state.timers) { row($0) }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            if state.canAdd {
                AddTimerButton { state.isAdding = true }.frame(height: Self.addHeight)
            }
        }
        .animation(.snappy(duration: 0.25), value: state.timers.map(\.id))
    }

    private func row(_ timer: RunningTimer) -> some View {
        HStack(spacing: 10) {
            RingIcon(systemImage: "timer", progress: .countdown(from: timer.start, to: timer.end), tint: TimerFeature.tint, size: 26)
                .id(timer.end)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: timer.title).font(.system(size: 13, weight: .semibold))
                Text("Ends at \(timer.end.formatted(date: .omitted, time: .shortened))").font(.system(size: 10)).foregroundStyle(.ink(.quiet))
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            CountdownText(until: timer.end)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(TimerFeature.tint)
                .fixedSize()
            RoundButton(systemImage: "plus", help: "One more minute", size: 26) { send(.adjust(timer.id, seconds: 60)) }
            RoundButton(systemImage: "xmark", help: "Stop", size: 26) { send(.cancel(timer.id)) }
        }
        .padding(.horizontal, 10)
        .frame(height: Self.rowHeight)
        .background(.surface(.card), in: .rect(cornerRadius: Corner.row, style: .continuous))
    }
}

private struct RunningTimerView: View {
    let timer: RunningTimer
    let add: () -> Void
    let send: (TimerFeature.Command) -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 14) {
                Button { send(.cancel(timer.id)) } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.red)
                        .frame(width: 44, height: 44)
                        .background(.red.opacity(0.18), in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(PressStyle())
                .help("Stop")
                VStack(alignment: .leading, spacing: 2) {
                    if !timer.name.isEmpty { Text(verbatim: timer.name).font(.system(size: 15, weight: .semibold)) }
                    Text("Ends at \(timer.end.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 12))
                        .foregroundStyle(.ink(.soft))
                    AddTimerButton(action: add)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                StepButton(systemImage: "minus") { send(.adjust(timer.id, seconds: -60)) }
                CountdownText(until: timer.end)
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(TimerFeature.tint)
                    .fixedSize()
                    .islandHero("timer.digits")
                StepButton(systemImage: "plus") { send(.adjust(timer.id, seconds: 60)) }
            }
            .frame(height: 58)
            TimelineView(.periodic(from: timer.start, by: 1)) { timeline in
                LevelGauge(
                    value: timer.end.timeIntervalSince(timeline.date) / max(timer.end.timeIntervalSince(timer.start), 1), tint: TimerFeature.tint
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
    /// Back to the timers that run. Nil without any.
    let cancel: (() -> Void)?
    let start: (Int, String) -> Void

    @State private var name = ""
    @AppStorage(TimerFeature.lastMinutes.key) private var minutes = TimerFeature.lastMinutes.defaultValue

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .bottom, spacing: 16) {
                IslandTextField(String(localized: "Name"), text: $name) { _ in begin() }
                    .padding(.horizontal, 10)
                    .frame(width: 130, height: 30)
                    .background(.surface(.card), in: .rect(cornerRadius: Corner.row, style: .continuous))
                    .padding(.bottom, 10)
                TimerRuler(minutes: $minutes, tint: TimerFeature.tint)
            }
            HStack(alignment: .center, spacing: 12) {
                CapsuleButton(title: "Start", tint: TimerFeature.tint, action: begin)
                if let cancel { RoundButton(systemImage: "chevron.left", help: "Back to the timers", action: cancel) }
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

    private func begin() {
        IslandKeyboard.giveBack()
        start(minutes, name)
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
        .task {
            place(at: minutes)
            // Asked before its first layout, the ruler can stay on the first minute. The same place asked again changes
            // nothing: it has to be taken away first. The island takes more or less time to open, hence several tries.
            let first = minutes
            for delay in [60, 200, 400] {
                try? await Task.sleep(for: .milliseconds(delay))
                guard !Task.isCancelled, dragStart == nil, minutes == first else { return }
                placingUntil = Date.now.addingTimeInterval(0.5)
                position = nil
                try? await Task.sleep(for: .milliseconds(20))
                place(at: minutes)
            }
        }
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
        .findable("Sound")
        .onChange(of: sound) { _, name in NSSound(named: name)?.play() }
    }
}
