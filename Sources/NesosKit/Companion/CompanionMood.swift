import Foundation
import SwiftUI

/// What the companion acts out. A feature gives one to its activities with `mood(_:)`.
nonisolated public enum CompanionMood: Equatable, Sendable {
    case hello
    case curious
    case sleeping
    case listening
    case typing
    /// Keeps an eye on a countdown, and comes back for its last seconds.
    case watching(until: Date)
    case cheering
    case hiding
    case startled
    /// Someone waits for an answer: stays until the activity goes, or for a while.
    case asking
    case eating
    case gulping
    /// The battery is low.
    case hungry
    /// The Mac slows down to cool.
    case hot
    /// Wears its headset.
    case calling

    /// A mood gives way only to one as strong.
    var rank: Int {
        switch self {
        case .curious, .sleeping: 1
        case .listening, .typing, .watching, .hungry, .hot, .calling: 2
        case .hello, .cheering, .hiding, .startled: 3
        case .asking: 4
        case .eating, .gulping: 5
        }
    }

    /// How long it lasts. Nil until told otherwise.
    var duration: TimeInterval? {
        switch self {
        case .hello, .cheering, .startled: 4
        case .curious, .hiding: 5
        case .typing: 8
        case .watching: 5
        case .hungry, .hot, .calling: 6
        case .listening, .sleeping: 10
        case .gulping: 1.6
        case .asking: 30
        case .eating: nil
        }
    }

    /// The least time between two outings, for what happens all day long.
    var pause: TimeInterval {
        switch self {
        case .listening, .typing, .watching: 180
        case .curious, .hungry: 600
        case .hot: 1800
        case .calling: 30
        default: 0
        }
    }

    /// For small moments it does not leave: the edge of the island swells, and two eyes open in it.
    func isPeek(at now: Date) -> Bool {
        switch self {
        case .curious, .typing, .sleeping, .hiding: true
        case .watching(let end): end.timeIntervalSince(now) > Companion.lastSeconds + 1
        default: false
        }
    }

    /// Slow moods need fewer frames.
    func frameRate(isPetted: Bool, isFollowing: Bool = false, isActing: Bool = false) -> Float {
        if ProcessInfo.processInfo.isLowPowerModeEnabled { return 15 }
        if isPetted || isFollowing || isActing { return 30 }
        return switch self {
        case .curious, .watching, .sleeping: 15
        case .typing, .hiding, .asking: 20
        default: 30
        }
    }

    /// How hard the island is pushed when it leaves. Zero for what stays inside.
    var kick: Double {
        switch self {
        case .gulping: 1
        case .startled: 0.8
        case .hello, .cheering, .asking, .listening, .eating, .hungry, .hot, .calling: 0.45
        default: 0
        }
    }

    /// Under an open island, only news and questions are worth the place.
    public var staysWhenOpen: Bool { rank >= 3 }

    public func isSameKind(as other: Self) -> Bool { name == other.name }

    var name: String {
        if case .watching = self { return "watching" }
        return "\(self)"
    }
}

nonisolated public enum CompanionColor: String, CaseIterable, Sendable {
    /// The black of the island: on a dark menu bar, only its eyes show.
    case black, blue, violet, pink, orange, green

    public var color: Color {
        switch self {
        case .black: .black
        case .blue: Color(red: 0.36, green: 0.68, blue: 0.99)
        case .violet: Color(red: 0.62, green: 0.61, blue: 1)
        case .pink: Color(red: 0.96, green: 0.56, blue: 0.72)
        case .orange: Color(red: 0.98, green: 0.65, blue: 0.32)
        case .green: Color(red: 0.31, green: 0.79, blue: 0.58)
        }
    }

    public var paint: CompanionPaint { CompanionPaint(body: color, eyes: eyes, accent: accent) }

    var eyes: Color { self == .black ? .white : Color(red: 0.07, green: 0.07, blue: 0.1) }

    /// For what floats beside it, on black.
    var accent: Color { self == .black ? .white : color }
}

/// The colours of a companion.
nonisolated public struct CompanionPaint: Sendable {
    let body: Color
    let eyes: Color
    let accent: Color

    static let island = CompanionColor.black.paint

    /// In the colour of an activity, with eyes that show on it.
    public init(tint: Color) {
        let light = tint.resolve(in: EnvironmentValues())
        let isLight = 0.3 * light.red + 0.59 * light.green + 0.11 * light.blue > 0.42
        self.init(body: tint, eyes: isLight ? Color(red: 0.07, green: 0.07, blue: 0.1) : .white, accent: isLight ? tint : .white)
    }

    init(body: Color, eyes: Color, accent: Color) {
        self.body = body
        self.eyes = eyes
        self.accent = accent
    }
}

/// Where the companion shows itself.
nonisolated public enum CompanionPlace: String, CaseIterable, Sendable {
    /// In the island, which makes room beside the notch. It covers no window.
    case island
    /// Out of the island, under its edge.
    case below
    /// Two eyes in the edge of the island.
    case eyes
}

/// The side of the notch where the island makes room for the companion.
nonisolated public enum CompanionSide: String, CaseIterable, Sendable {
    case left, right
}

public enum CompanionSettings {
    public static let side = Setting.feature("companion", "side", default: CompanionSide.left.rawValue)
    public static let place = Setting.feature("companion", "place", default: CompanionPlace.island.rawValue)
    public static let defaultName = "Ploc"
    public static let name = Setting.feature("companion", "name", default: defaultName)
    public static let showsName = Setting.feature("companion", "showsName", default: true)
    /// Wears the colour of what it reacts to: the artwork, a build.
    public static let followsActivity = Setting.feature("companion", "followsActivity", default: false)
    /// Sits on the progress bar of the open player.
    public static let sits = Setting.feature("companion", "sits", default: true)
    public static let color = Setting.feature("companion", "color", default: CompanionColor.violet.rawValue)
}
