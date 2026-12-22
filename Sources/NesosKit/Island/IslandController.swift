import Observation

@MainActor
@Observable
public final class IslandController: ActivitySink {
    public struct Entry: Identifiable {
        public let id: ActivityID
        public let activity: IslandActivity
        public let sequence: Int
        /// Changes each time the effect of the activity should play.
        public let effectRun: Int
    }

    public private(set) var entries: [ActivityID: Entry] = [:]
    public private(set) var isExpanded = false {
        didSet {
            if isExpanded, blocksExpansion { isExpanded = false }
            if !isExpanded, focused != nil { focused = nil }
            if isPeeking { isPeeking = false }
        }
    }

    @ObservationIgnored public var blocksExpansion = false {
        didSet {
            if blocksExpansion {
                hoverTask?.cancel()
                isExpanded = false
            }
        }
    }

    public private(set) var isPeeking = false
    /// How long the peek lasts before the island opens. Nil opens it at once.
    @ObservationIgnored public var peekTime: Duration?
    /// Keeps the island open a while when the pointer leaves, such as for a menu.
    @ObservationIgnored public var holdsOpen = false
    public let pull = IslandPull()
    public let companion = Companion()

    public private(set) var hidden: Set<ActivityID> = []
    public var featureOrder: [FeatureID] = []

    public private(set) var isDraggingFiles = false
    public private(set) var isHoveringBubble = false
    private var focused: ActivityID?

    /// Pages to move by, for a view that follows `total`.
    public private(set) var pageMoves = PageMoves()

    public struct PageMoves: Equatable {
        public private(set) var total = 0
        public private(set) var last = 0

        public init() {}

        mutating func add(_ pages: Int) {
            total += 1
            last = pages
        }
    }

    public func movePage(by pages: Int) { pageMoves.add(pages) }

    @ObservationIgnored public var hoverInDelay: Duration
    @ObservationIgnored public var hoverOutDelay: Duration
    @ObservationIgnored public var expandsOnHover = true

    @ObservationIgnored private var nextSequence = 0
    @ObservationIgnored private var expirations: [ActivityID: Task<Void, Never>] = [:]
    @ObservationIgnored private var hoverTask: Task<Void, Never>?
    @ObservationIgnored private var isHovering = false

    public init(hoverInDelay: Duration = .milliseconds(80), hoverOutDelay: Duration = .milliseconds(250)) {
        self.hoverInDelay = hoverInDelay
        self.hoverOutDelay = hoverOutDelay
    }

    public var ranked: [Entry] {
        entries.values
            .filter { !hidden.contains($0.id) }
            .sorted { rank($0) > rank($1) }
    }

    public var current: Entry? { ranked.first }

    public var hidesFromCapture: Bool { entries.values.contains { $0.activity.isHiddenFromCapture } }

    public var secondary: Entry? { ranked.dropFirst().first }

    private func rank(_ entry: Entry) -> (Int, Int, ActivityPriority, Int) {
        let isAlert = entry.id == focused ? 3 : entry.activity.banner != nil ? 2 : entry.activity.priority >= .critical ? 1 : 0
        let userRank = featureOrder.firstIndex(of: entry.id.feature).map { featureOrder.count - $0 } ?? 0
        return (isAlert, userRank, entry.activity.priority, entry.sequence)
    }

    public var mode: IslandMode {
        if isExpanded { return .expanded }
        if isPeeking { return .peek }
        return current == nil ? .idle : .compact
    }

    public func present(_ activity: IslandActivity, from feature: FeatureID) {
        let id = ActivityID(feature: feature, key: activity.key)
        let sequence = entries[id]?.sequence ?? takeSequence()
        let previous = entries[id]
        var effectRun = previous?.effectRun ?? 0
        if activity.effect != nil, previous?.activity.effect != activity.effect || activity.lifetime != .persistent {
            effectRun = takeSequence()
        }
        entries[id] = Entry(id: id, activity: activity, sequence: sequence, effectRun: effectRun)
        if case .transient = activity.lifetime { hidden.remove(id) }
        if let mood = activity.mood {
            if previous?.activity.mood != mood || activity.lifetime != .persistent { companion.feel(mood, about: id, tint: activity.accent) }
        } else {
            companion.forget(id)
        }
        scheduleExpiration(for: id, lifetime: activity.lifetime)
    }

    public func dismiss(_ id: ActivityID) {
        expirations.removeValue(forKey: id)?.cancel()
        entries[id] = nil
        hidden.remove(id)
        companion.forget(id)
    }

    public func dismissAll(from feature: FeatureID) {
        for id in entries.keys where id.feature == feature {
            dismiss(id)
        }
    }

    public func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        scheduleHover()
    }

    private func scheduleHover() {
        hoverTask?.cancel()
        if isHovering { enter() } else { leave() }
    }

    private func enter() {
        guard !isExpanded, expandsOnHover || peekTime != nil else { return }
        hoverTask = Task { [weak self, hoverInDelay, peekTime] in
            try? await Task.sleep(for: hoverInDelay)
            guard !Task.isCancelled else { return }
            if let peekTime {
                self?.startPeeking()
                guard self?.expandsOnHover == true else { return }
                try? await Task.sleep(for: peekTime)
                guard !Task.isCancelled else { return }
            }
            self?.isExpanded = true
        }
    }

    private func leave() {
        let delay = isPeeking ? min(hoverOutDelay, .milliseconds(120)) : holdsOpen ? .seconds(4) : hoverOutDelay
        hoverTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.isExpanded = false
        }
    }

    private func startPeeking() {
        if !blocksExpansion, !isExpanded { isPeeking = true }
    }

    /// Fingers on the island: it must not open under them.
    public func beginPull() { hoverTask?.cancel() }

    public func endPull(_ outcome: IslandSwipe.Outcome?) {
        switch outcome {
        case .up: swipeUp()
        case .down: swipeDown()
        case nil: scheduleHover()
        }
    }

    public func expand() { isExpanded = true }
    public func collapse() { isExpanded = false }

    public func expand(on id: ActivityID) {
        guard entries[id] != nil else { return }
        hoverTask?.cancel()
        hidden.remove(id)
        focused = id
        isExpanded = true
    }

    public func collapseIfIdle() {
        guard !isHovering, !isDraggingFiles else { return }
        hoverTask?.cancel()
        isExpanded = false
    }

    public func setHoveringBubble(_ hovering: Bool) {
        if isHoveringBubble != hovering { isHoveringBubble = hovering }
    }

    public func beginFileDrag() {
        hoverTask?.cancel()
        isDraggingFiles = true
        companion.smellFile()
        isExpanded = true
    }

    public func endFileDrag(dropped: Bool = false) {
        guard isDraggingFiles else { return }
        isDraggingFiles = false
        companion.fileLeft(eaten: dropped)
        if !isHovering { isExpanded = false }
    }

    public func swipeUp() {
        if isExpanded {
            hoverTask?.cancel()
            isExpanded = false
        } else {
            hoverTask?.cancel()
            isPeeking = false
            if let current { hidden.insert(current.id) }
        }
    }

    public func swipeDown() {
        if !hidden.isEmpty {
            hidden.removeAll()
        } else {
            hoverTask?.cancel()
            isExpanded = true
        }
    }

    public func toggleExpanded() {
        hoverTask?.cancel()
        isExpanded.toggle()
    }

    private func takeSequence() -> Int {
        defer { nextSequence += 1 }
        return nextSequence
    }

    private func scheduleExpiration(for id: ActivityID, lifetime: ActivityLifetime) {
        expirations.removeValue(forKey: id)?.cancel()
        guard case .transient(let duration) = lifetime else { return }
        expirations[id] = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.dismiss(id)
        }
    }
}
