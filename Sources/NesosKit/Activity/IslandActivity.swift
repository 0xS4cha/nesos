import SwiftUI

public struct IslandActivity {
    public let key: String
    public var priority: ActivityPriority
    public var lifetime: ActivityLifetime
    public var accent: Color?
    public var compactWidth: CGFloat?
    public let leading: AnyView
    public let trailing: AnyView
    public let expanded: AnyView?
    public private(set) var bubble: AnyView?
    public private(set) var stop: (() -> Void)?
    public private(set) var showsOnLockScreen = true
    public private(set) var expandedHeight: CGFloat?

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

    /// Makes the open island shorter than usual while it shows this activity.
    public func fitted(to height: CGFloat) -> Self {
        var copy = self
        copy.expandedHeight = height
        return copy
    }

    public func hiddenOnLockScreen() -> Self {
        var copy = self
        copy.showsOnLockScreen = false
        return copy
    }
}
