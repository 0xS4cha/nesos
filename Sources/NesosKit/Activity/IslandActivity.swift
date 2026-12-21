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
}
