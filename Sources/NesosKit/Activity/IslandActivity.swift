import SwiftUI

public struct IslandActivity {
    public let key: String
    public var priority: ActivityPriority
    public var lifetime: ActivityLifetime
    public var accent: Color?
    /// The most each side of the notch can take. They take what their content needs, and stay equal.
    public var compactWidth: CGFloat?
    public let leading: AnyView
    public let trailing: AnyView
    public private(set) var expanded: AnyView?
    public private(set) var bubble: AnyView?
    public private(set) var stop: (() -> Void)?
    public private(set) var showsOnLockScreen = true
    private var fittedHeight: (() -> CGFloat?)?
    public var expandedHeight: CGFloat? { fittedHeight?() }
    public private(set) var heroes: [IslandHero] = []
    public private(set) var peek: AnyView?
    public private(set) var effect: IslandEffect?
    public private(set) var mood: CompanionMood?
    public private(set) var banner: IslandBanner?
    public private(set) var isHiddenFromCapture = false
    public private(set) var page: FeatureID?
    public private(set) var announces = false
    public private(set) var covered: FeatureID?

    public init<Leading: View, Trailing: View, Expanded: View>(
        key: String,
        priority: ActivityPriority = .normal,
        lifetime: ActivityLifetime = .persistent,
        accent: Color? = nil,
        compactWidth: CGFloat? = nil,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder expanded: () -> Expanded
    ) {
        self.key = key
        self.priority = priority
        self.lifetime = lifetime
        self.accent = accent
        self.compactWidth = compactWidth
        self.leading = AnyView(leading())
        self.trailing = AnyView(trailing())
        self.expanded = AnyView(expanded())
    }

    public init<Leading: View, Trailing: View>(
        key: String,
        priority: ActivityPriority = .normal,
        lifetime: ActivityLifetime = .persistent,
        accent: Color? = nil,
        compactWidth: CGFloat? = nil,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.key = key
        self.priority = priority
        self.lifetime = lifetime
        self.accent = accent
        self.compactWidth = compactWidth
        self.leading = AnyView(leading())
        self.trailing = AnyView(trailing())
        self.expanded = nil
    }

    /// The glyph shown when the activity waits beside the island. Defaults to `leading`.
    public func bubble(@ViewBuilder _ content: () -> some View) -> Self {
        var copy = self
        copy.bubble = AnyView(content())
        return copy
    }

    /// Adds a stop button to the bubble.
    public func onStop(_ action: @escaping () -> Void) -> Self {
        var copy = self
        copy.stop = action
        return copy
    }

    /// Makes the open island shorter than usual while it shows this activity. Read again when what it depends on changes.
    public func fitted(to height: @autoclosure @escaping () -> CGFloat?) -> Self {
        var copy = self
        copy.fittedHeight = height
        return copy
    }

    /// Replaces the page of the open island.
    public func expanding(@ViewBuilder _ content: () -> some View) -> Self {
        var copy = self
        copy.expanded = AnyView(content())
        return copy
    }

    /// Draws what travels between the closed and the open island, where `islandHero(_:)` marks its two places.
    public func hero(_ id: String, @ViewBuilder _ content: @escaping (IslandHero.Phase) -> some View) -> Self {
        var copy = self
        copy.heroes.append(IslandHero(id: id) { AnyView(content($0)) })
        return copy
    }

    /// One line shown under the closed island when the pointer rests on it.
    public func peek(@ViewBuilder _ content: () -> some View) -> Self {
        var copy = self
        copy.peek = AnyView(content())
        return copy
    }

    /// Shows the peek by itself when the activity arrives: as long as it lives when it is transient, else for a moment.
    /// For what does not fit beside the notch.
    public func announcing(_ announces: Bool = true) -> Self {
        var copy = self
        copy.announces = announces
        return copy
    }

    /// Plays on the whole island when the activity arrives.
    public func arriving(with effect: IslandEffect?) -> Self {
        var copy = self
        copy.effect = effect
        return copy
    }

    /// How the companion takes it, when it is on.
    public func mood(_ mood: CompanionMood?) -> Self {
        var copy = self
        copy.mood = mood
        return copy
    }

    /// Stays under the closed island as long as the activity lives. Such an activity keeps the island: short alerts
    /// go to the bubble. The view leaves when the island opens and comes back when it closes.
    public func banner(width: CGFloat, height: CGFloat, @ViewBuilder _ content: () -> some View) -> Self {
        var copy = self
        copy.banner = IslandBanner(size: CGSize(width: width, height: height), view: AnyView(content()))
        return copy
    }

    /// Leaves the whole island out of screenshots, recordings and shared screens while the activity lives.
    public func hiddenFromCapture(_ isHidden: Bool = true) -> Self {
        var copy = self
        copy.isHiddenFromCapture = isHidden
        return copy
    }

    /// The page the island opens on, for an activity without a view of its own.
    public func opening(page: FeatureID) -> Self {
        var copy = self
        copy.page = page
        return copy
    }

    /// Says all that another feature shows: that one stays away while this activity is in sight.
    public func covering(_ feature: FeatureID) -> Self {
        var copy = self
        copy.covered = feature
        return copy
    }

    /// For what others must not see. While the Mac is locked, the island does as if the activity was not there.
    public func hiddenOnLockScreen() -> Self {
        var copy = self
        copy.showsOnLockScreen = false
        return copy
    }
}

public struct IslandBanner {
    public let size: CGSize
    public let view: AnyView
}

nonisolated public enum IslandEffect: Hashable, Sendable {
    /// A glow running along the edge, for good news.
    case wave
    /// A short shake, for what went wrong.
    case shake
}
