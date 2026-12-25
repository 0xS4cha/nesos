import Foundation
import Observation

nonisolated public struct Profile: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public var name: String
    public var symbol: String
    /// The identifier of the macOS Focus that turns this profile on.
    public var focus: String?
    var enabled: [String]
    var disabled: [String]
    var settings: [String: String]

    /// Read from a file: only what a profile can hold.
    @MainActor
    var cleaned: Profile {
        var copy = self
        copy.name = String(name.prefix(30))
        copy.settings = settings.filter { ProfileStore.scoped.contains($0.key) }
        return copy
    }
}

nonisolated public enum ProfileTemplate: CaseIterable, Sendable {
    case work, personal, presentation, copy

    public var name: String {
        switch self {
        case .work: String(localized: "Work")
        case .personal: String(localized: "Personal")
        case .presentation: String(localized: "Presentation")
        case .copy: String(localized: "New Profile")
        }
    }

    public var symbol: String {
        switch self {
        case .work: "briefcase.fill"
        case .personal: "house.fill"
        case .presentation: "play.rectangle.fill"
        case .copy: "square.on.square"
        }
    }

    /// What should not appear in front of an audience.
    var turnedOff: Set<FeatureID> {
        guard self == .presentation else { return [] }
        return [
            "messages", "clipboard", "calendar", "claude", "codex", "github", "widgets", "localAPI",
            "screenshots", "shelf", "transfers", "bluetooth", "network", "drives", "updates", "companion",
        ]
    }
}

/// Named sets of features, order, pages and look. What is changed in Settings
/// belongs to the active profile, and is put away when another one takes over.
@MainActor
@Observable
public final class ProfileStore {
    public private(set) var profiles: [Profile]
    public private(set) var activeID: String
    @ObservationIgnored public var didSwitch: (Profile) -> Void = { _ in }

    @ObservationIgnored private let host: FeatureHost
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var lastFocus: String??

    private static let listKey = "profiles.list"
    private static let activeKey = "profiles.active"
    private static let returnKey = "profiles.return"

    static let scoped = [
        IslandSettings.featureOrder, IslandSettings.pageOrder, IslandSettings.hiddenPages, IslandSettings.shownPages,
        IslandSettings.home, IslandSettings.look,
        IslandSettings.widgetStyle, IslandSettings.headerClock, IslandSettings.levelStyle,
    ].map(\.key)

    public init(host: FeatureHost, defaults: UserDefaults = .standard) {
        self.host = host
        self.defaults = defaults
        let saved = defaults.data(forKey: Self.listKey).flatMap { try? JSONDecoder().decode([Profile].self, from: $0) } ?? []
        let main = Profile(id: "main", name: String(localized: "Main"), symbol: "capsule.fill", focus: nil, enabled: [], disabled: [], settings: [:])
        let list = saved.isEmpty ? [main] : saved
        profiles = list
        let active = defaults.string(forKey: Self.activeKey)
        activeID = list.first { $0.id == active }?.id ?? list[0].id
    }

    public var active: Profile { profiles.first { $0.id == activeID } ?? profiles[0] }
    public var usesFocus: Bool { profiles.contains { $0.focus != nil } }

    public func activate(_ id: String) {
        returnTo = nil
        change(to: id)
    }

    public func activateNext() {
        guard let index = profiles.firstIndex(where: { $0.id == activeID }), profiles.count > 1 else { return }
        activate(profiles[(index + 1) % profiles.count].id)
    }

    @discardableResult
    public func add(_ template: ProfileTemplate) -> Profile {
        var profile = captured(active)
        let off = template.turnedOff
        profile = Profile(
            id: UUID().uuidString, name: freeName(template.name), symbol: template.symbol, focus: nil,
            enabled: profile.enabled.filter { !off.contains(FeatureID($0)) },
            disabled: Array(Set(profile.disabled).union(off.map(\.rawValue))).sorted(),
            settings: profile.settings
        )
        profiles.append(profile)
        save()
        return profile
    }

    /// Every profile as it is now: the active one keeps its choices elsewhere until another takes over.
    public var current: [Profile] { profiles.map { $0.id == activeID ? captured($0) : $0 } }

    /// Adds a profile read from a file, without turning it on.
    @discardableResult
    public func add(_ shared: Profile) -> Profile {
        let profile = Profile(
            id: UUID().uuidString, name: freeName(shared.name), symbol: shared.symbol, focus: nil,
            enabled: shared.enabled, disabled: shared.disabled, settings: shared.settings
        )
        profiles.append(profile)
        save()
        return profile
    }

    public func update(_ id: String, _ edit: (inout Profile) -> Void) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        edit(&profiles[index])
        // One Focus turns on one profile.
        if let focus = profiles[index].focus {
            for other in profiles.indices where other != index && profiles[other].focus == focus { profiles[other].focus = nil }
        }
        save()
    }

    public func remove(_ id: String) {
        guard profiles.count > 1, let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        if returnTo == id { returnTo = nil }
        if id == activeID { activate(profiles[index == 0 ? 1 : 0].id) }
        profiles.removeAll { $0.id == id }
        save()
    }

    /// Follows the Focus until it ends, then goes back, unless another profile was chosen by hand meanwhile.
    public func focusChanged(to focus: String?) {
        // The first answer always counts: the Focus may have changed while Nesos was closed.
        if let lastFocus, focus == lastFocus { return }
        lastFocus = .some(focus)
        if let focus, let target = profiles.first(where: { $0.focus == focus }) {
            guard target.id != activeID else { return }
            if returnTo == nil { returnTo = activeID }
            change(to: target.id)
        } else if let back = returnTo {
            returnTo = nil
            change(to: back)
        }
    }

    /// Kept on disk: the Focus may end after a restart.
    private var returnTo: String? {
        get { defaults.string(forKey: Self.returnKey) }
        set { defaults.set(newValue, forKey: Self.returnKey) }
    }

    private func change(to id: String) {
        guard id != activeID, let target = profiles.first(where: { $0.id == id }) else { return }
        profiles = profiles.map { $0.id == activeID ? captured($0) : $0 }
        activeID = id
        for key in Self.scoped {
            if let value = target.settings[key] { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
        host.apply(enabled: Set(target.enabled.map { FeatureID($0) }), disabled: Set(target.disabled.map { FeatureID($0) }))
        save()
        didSwitch(target)
    }

    private func captured(_ profile: Profile) -> Profile {
        var copy = profile
        copy.enabled = host.enabled.map(\.rawValue).sorted()
        copy.disabled = host.disabled.map(\.rawValue).sorted()
        copy.settings = Dictionary(uniqueKeysWithValues: Self.scoped.compactMap { key in defaults.string(forKey: key).map { (key, $0) } })
        return copy
    }

    private func freeName(_ name: String) -> String {
        let taken = Set(profiles.map(\.name))
        guard taken.contains(name) else { return name }
        return (2...).lazy.map { "\(name) \($0)" }.first { !taken.contains($0) } ?? name
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(profiles), forKey: Self.listKey)
        defaults.set(activeID, forKey: Self.activeKey)
    }
}
