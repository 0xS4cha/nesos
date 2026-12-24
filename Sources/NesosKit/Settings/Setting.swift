import Foundation
import SwiftUI

public struct Setting<Value: Sendable>: Sendable {
    public let key: String
    public let defaultValue: Value

    public init(key: String, default defaultValue: Value) {
        self.key = key
        self.defaultValue = defaultValue
    }

    public static func feature(_ feature: FeatureID, _ name: String, default defaultValue: Value) -> Self {
        Self(key: "feature.\(feature.rawValue).\(name)", default: defaultValue)
    }

    public var value: Value {
        get { UserDefaults.standard.object(forKey: key) as? Value ?? defaultValue }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    public var binding: Binding<Value> {
        Binding(get: { value }, set: { value = $0 })
    }
}

nonisolated public enum IslandStyle: String, CaseIterable, Sendable {
    case automatic
    case notch
    case floating
}

nonisolated public enum HeaderClock: String, CaseIterable, Sendable {
    case hidden
    case date
    case time
    case dateAndTime
}

nonisolated public enum LevelStyle: String, CaseIterable, Sendable {
    case bar
    case ring
    case percent
}

nonisolated public enum IslandLook: String, CaseIterable, Sendable {
    case minimal
    case glass
    case classic
}

nonisolated public enum WidgetStyle: String, CaseIterable, Sendable {
    case followSystem
    case standard
    case dark
    case clear
    case tinted

    public static var system: WidgetStyle {
        CFPreferencesAppSynchronize("com.apple.widgets" as CFString)
        let value = CFPreferencesCopyAppValue("widgetAppearance" as CFString, "com.apple.widgets" as CFString) as? Int
        return switch value {
        case 1: .dark
        case 2: .clear
        case 3: .tinted
        default: .standard
        }
    }
}

public enum IslandSettings {
    public static let hoverDelayMilliseconds = Setting(key: "island.hoverDelay", default: 80.0)
    /// The blocks of the home page, see `HomeBoard`. The timer only shows when an earlier one is not there.
    public static let home = Setting(key: "island.home", default: "full nowplaying\nfull calendar\nfull timer")
    public static let peeks = Setting(key: "island.peeks", default: true)
    public static let rememberLastPage = Setting(key: "island.rememberLastPage", default: false)
    public static let hidesInFullScreen = Setting(key: "island.hidesInFullScreen", default: false)
    public static let opensOnHover = Setting(key: "island.opensOnHover", default: true)
    public static let style = Setting(key: "island.style", default: IslandStyle.automatic.rawValue)
    public static let showsAccentOutline = Setting(key: "island.accentOutline", default: true)
    public static let headerClock = Setting(key: "island.headerClock", default: HeaderClock.date.rawValue)
    public static let levelStyle = Setting(key: "island.levelStyle", default: LevelStyle.bar.rawValue)
    public static let display = Setting(key: "island.display", default: "automatic")
    public static let expandedWidth = Setting(key: "island.expandedWidth", default: 480.0)
    public static let expandedHeight = Setting(key: "island.expandedHeight", default: 176.0)
    public static let notchHeightOffset = Setting(key: "island.notchHeightOffset", default: 0.0)
    public static let notchWidthOffset = Setting(key: "island.notchWidthOffset", default: 0.0)
    public static let featureOrder = Setting(key: "island.featureOrder", default: "")
    /// Page ids, one per line: a widget's id holds its file name, which may contain commas.
    public static let pageOrder = Setting(key: "island.pageOrder", default: "")
    public static let hiddenPages = Setting(key: "island.hiddenPages", default: "")
    /// Pages that are off by default and were turned on.
    public static let shownPages = Setting(key: "island.shownPages", default: "")
    public static let look = Setting(key: "island.look", default: IslandLook.minimal.rawValue)
    public static let widgetStyle = Setting(key: "island.widgetStyle", default: WidgetStyle.followSystem.rawValue)
    public static let showsMenuBarIcon = Setting(key: "app.menuBarIcon", default: true)
    public static let showsOnLockScreen = Setting(key: "island.lockScreen", default: true)
    /// The features the user took off the lock screen, separated by commas.
    public static let hiddenOnLockScreen = Setting(key: "island.lockScreenHidden", default: "")
    public static let showsEventTitlesWhenLocked = Setting(key: "island.lockScreenEventTitles", default: false)
    public static let opensOnLockScreen = Setting(key: "island.opensWhenLocked", default: false)
    public static let onboardingRevision = Setting(key: "app.onboardingRevision", default: 0)
}
