import CoreGraphics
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
            if isExpanded, blocksExpansion || isConcealed { isExpanded = false }
            if isExpanded != oldValue { openedOn = isExpanded ? current?.id : nil }
            if !isExpanded, focused != nil { focused = nil }
            if isPeeking { isPeeking = false }
        }
    }

    /// What the island was opened for. Its page stays while someone uses it.
    @ObservationIgnored private var openedOn: ActivityID?

    @ObservationIgnored public var blocksExpansion = false {
        didSet {
            if blocksExpansion {
                hoverTask?.cancel()
                isExpanded = false
            }
        }
    }

    public private(set) var isPeeking = false
    /// The activity whose line shows by itself.
    public private(set) var announced: ActivityID?
    @ObservationIgnored private var announcement: Task<Void, Never>?
    public static let announcementTime = Duration.seconds(4)

    /// Only what others may see shows, and no line of text.
    public var isLocked = false {
        didSet { closeIfConcealed() }
    }

    /// A video plays in full screen, and the island leaves it the whole screen.
    public var yieldsToVideo = false {
        didSet { closeIfConcealed() }
    }

    /// Nothing shows, and nothing opens the island. The lock screen covers the video, so the island is back there.
    public var isConcealed: Bool { yieldsToVideo && !isLocked }

    private func closeIfConcealed() {
        guard isConcealed else { return }
        hoverTask?.cancel()
        isExpanded = false
    }

    /// What the content of the closed island needs, once it has been laid out. Kept after a dismissal: an activity that
    /// comes back while its view still leaves gets that same view, which is not measured again.
    public private(set) var slotWidths: [ActivityID: CGFloat] = [:]
    public private(set) var lineWidths: [ActivityID: CGFloat] = [:]

    public func measured(slot width: CGFloat, of id: ActivityID) {
        if entries[id] != nil, abs((slotWidths[id] ?? 0) - width) > 0.5 { slotWidths[id] = width }
    }

    public func measured(line width: CGFloat, of id: ActivityID) {
        if entries[id] != nil, abs((lineWidths[id] ?? 0) - width) > 0.5 { lineWidths[id] = width }
    }

    /// How long the peek lasts before the island opens. Nil opens it at once.
    @ObservationIgnored public var peekTime: Duration?
    /// Keeps the island open a while when the pointer leaves, such as for a menu.
    @ObservationIgnored public var holdsOpen = false
    /// Someone types in the open island: it waits for them, wherever the pointer is.
    @ObservationIgnored public var isTyping = false {
        didSet { if oldValue, !isTyping, !isHovering { scheduleHover() } }
    }
    public let pull = IslandPull()
    public let companion = Companion()

    public private(set) var hidden: Set<ActivityID> = []
    public var featureOrder: [FeatureID] = []

    public private(set) var isDraggingFiles = false
    public private(set) var isHoveringBubble = false
    private var focused: ActivityID?

    @ObservationIgnored public var lastPage: FeatureID?

    /// Different activities can open the same feature page.
    public struct ActivityPage: Equatable {
        let activity: ActivityID
        let page: FeatureID
    }

    public var priorityPage: FeatureID? { activityPage?.page }

    public var activityPage: ActivityPage? {
        guard let current else { return nil }
        let activity = current.activity
        if let page = activity.page { return ActivityPage(activity: current.id, page: page) }
        guard activity.expanded != nil,
              current.id == focused || activity.banner != nil || activity.priority > .ambient else { return nil }
        return ActivityPage(activity: current.id, page: current.id.feature)
    }

    public func openingPage(in pages: [FeatureID], rememberLastPage: Bool, requested: FeatureID? = nil) -> FeatureID? {
        if let requested, pages.contains(requested) { return requested }
        guard rememberLastPage else { return pages.first }
        if let priorityPage, pages.contains(priorityPage) { return priorityPage }
        if let lastPage, pages.contains(lastPage) { return lastPage }
        return pages.first
    }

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
        let shown = entries.values.filter { !hidden.contains($0.id) && (!isLocked || $0.activity.showsOnLockScreen) }
        let covered = Set(shown.compactMap(\.activity.covered))
        return shown
            .filter { !covered.contains($0.id.feature) }
            .sorted { rank($0) > rank($1) }
    }

    public var current: Entry? { ranked.first }

    public var hidesFromCapture: Bool { entries.values.contains { $0.activity.isHiddenFromCapture } }

    public var secondary: Entry? { ranked.dropFirst().first { $0.activity.priority > .ambient } }

    private func rank(_ entry: Entry) -> (Int, Int, ActivityPriority, Int) {
        let isAlert = entry.id == focused ? 3 : entry.activity.banner != nil ? 2 : entry.activity.priority >= .critical ? 1
            : entry.activity.priority <= .ambient ? -1 : 0
        let userRank = featureOrder.firstIndex(of: entry.id.feature).map { featureOrder.count - $0 } ?? 0
        return (isAlert, userRank, entry.activity.priority, entry.sequence)
    }

    public var mode: IslandMode {
        if isExpanded { return .expanded }
        guard let current else { return isPeeking ? .peek : .idle }
        if isLocked { return .compact }
        return isPeeking || (announced == current.id && current.activity.peek != nil) ? .peek : .compact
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
        if activity.announces, previous == nil || activity.lifetime != .persistent { announce(id, lifetime: activity.lifetime) }
        scheduleExpiration(for: id, lifetime: activity.lifetime)
    }

    private func announce(_ id: ActivityID, lifetime: ActivityLifetime) {
        announcement?.cancel()
        announced = id
        guard lifetime == .persistent else { return }
        announcement = Task { [weak self] in
            try? await Task.sleep(for: Self.announcementTime)
            guard !Task.isCancelled else { return }
            self?.announced = nil
        }
    }

    public func dismiss(_ id: ActivityID) {
        expirations.removeValue(forKey: id)?.cancel()
        entries[id] = nil
        if announced == id { announced = nil }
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
        guard !isTyping else { return }
        let delay = isPeeking ? min(hoverOutDelay, .milliseconds(120)) : holdsOpen ? .seconds(4) : hoverOutDelay
        hoverTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.isExpanded = false
        }
    }

    private func startPeeking() {
        if !blocksExpansion, !isConcealed, !isExpanded { isPeeking = true }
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
        guard !isHovering, !isDraggingFiles, !isTyping else { return }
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
            while !Task.isCancelled, self?.openedOn == id { try? await Task.sleep(for: .milliseconds(200)) }
            guard !Task.isCancelled else { return }
            self?.dismiss(id)
        }
    }
}
