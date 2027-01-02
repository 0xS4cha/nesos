import Foundation

/// The settings in a file: all of them, for another Mac, or one profile, to share.
@MainActor
public struct SettingsBackup {
    public enum Failure: Error { case notNesos, tooRecent }

    /// Every stored setting is in one of these two lists: `SettingsBackupTests` looks for it. Only the first is written to
    /// the file.
    nonisolated static let travelling: Set<String> = Set([
        "island.hoverDelay", "island.home", "island.peeks", "island.rememberLastPage", "island.hidesOverVideos", "island.opensOnHover",
        "island.style", "island.accentOutline", "island.headerClock", "island.levelStyle", "island.expandedWidth", "island.expandedHeight",
        "island.featureOrder", "island.pageOrder", "island.hiddenPages", "island.shownPages", "island.look", "island.widgetStyle",
        "island.lockScreen", "island.lockScreenHidden", "island.lockScreenEventTitles", "island.opensWhenLocked",
        "app.menuBarIcon", "feedback.haptics", "feedback.sounds", "shortcuts", "host.enabledFeatures", "host.disabledFeatures",
        "feature.companion.side", "feature.companion.place", "feature.companion.name", "feature.companion.showsName",
        "feature.companion.followsActivity", "feature.companion.sits", "feature.companion.color",
        "feature.calls.onlyCallApps", "feature.messages.preview", "feature.messages.messagingOnly", "feature.calendar.leadMinutes",
        "feature.teleprompter.wordsPerMinute", "feature.teleprompter.fontSize", "feature.teleprompter.followsVoice", "feature.teleprompter.hiddenFromCapture",
        "feature.nowplaying.hideDelay", "feature.nowplaying.lyrics", "feature.nowplaying.artworkColor", "feature.appVolume.volumes",
        "feature.network.vpn", "feature.timer.lastMinutes", "feature.timer.sound", "feature.updates.automatic", "feature.lockScreen.sound",
        "feature.bluetooth.disconnections", "feature.toolbox.colorFormat", "feature.toolbox.cleaningSeconds", "feature.toolbox.awake",
        "feature.toolbox.picker", "feature.toolbox.cleaning", "feature.battery.lowThreshold", "feature.battery.fullCharge",
        "feature.mirror.flips", "feature.clipboard.limit", "feature.clipboard.suggests",
        "feature.claude.announcesEnd", "feature.claude.shortcuts", "feature.codex.announcesEnd", "feature.codex.shortcuts",
    ])

    /// What belongs to this Mac or to its user, and what the file has in another form.
    nonisolated static let staying: Set<String> = [
        // Private: texts, files and colours the user keeps.
        "feature.clipboard.pinned", "feature.shelf.items", "feature.teleprompter.script", "feature.toolbox.colors",
        // This Mac: its screens, its camera, what it has already shown.
        "island.display", "island.notchHeightOffset", "island.notchWidthOffset", "feature.mirror.camera", "app.onboardingRevision", "feature.updates.seenVersion",
        "feature.companion.hasSaidHello", "feature.mediakeys.hadAccess", "feature.mediakeys.hasAsked", "feature.claude.hasCalled", "feature.codex.hasCalled", "profiles.return", "profiles.automatic",
        // Written by `ProfileStore` and by the widgets themselves, see `IslandFeature.backup`.
        "profiles.list", "profiles.active", "feature.widgets.active", "feature.widgets.installed", "feature.widgets.library",
        "feature.widgets.desktop", "feature.widgets.pinned", "feature.widgets.muted", "feature.widgets.alerts",
    ]

    /// A file can be edited by hand: a number out of these would leave the island unusable.
    private static let limits: [String: ClosedRange<Double>] = [
        "island.hoverDelay": 0...500, "island.expandedWidth": 420...640, "island.expandedHeight": 150...260,
        "feature.teleprompter.wordsPerMinute": 60...260, "feature.teleprompter.fontSize": 14...48, "feature.timer.lastMinutes": 1...180,
        "feature.toolbox.cleaningSeconds": 30...120, "feature.clipboard.limit": 1...50, "feature.nowplaying.hideDelay": 0...300,
        "feature.battery.lowThreshold": 5...50, "feature.calendar.leadMinutes": 1...60,
    ]

    private static let format = 1
    private static let maximumSize = 1 << 20

    /// Empty when the file only holds a profile.
    let settings: [String: Any]
    public let profiles: [Profile]
    let active: String?
    /// What features wrote themselves, by feature.
    let features: [String: Data]

    public var isOneProfile: Bool { settings.isEmpty && features.isEmpty && profiles.count == 1 }

    /// All that can leave this Mac.
    public init(of host: FeatureHost, profiles store: ProfileStore, defaults: UserDefaults = .standard) {
        settings = Dictionary(uniqueKeysWithValues: Self.travelling.compactMap { key in
            defaults.object(forKey: key).flatMap { Self.isValue($0) && JSONSerialization.isValidJSONObject([$0]) ? (key, $0) : nil }
        })
        profiles = store.current
        active = store.activeID
        features = Dictionary(uniqueKeysWithValues: host.features.compactMap { feature in feature.backup.map { (feature.descriptor.id.rawValue, $0) } })
    }

    /// One profile, for someone else, without what turns it on: they choose when.
    public init(sharing profile: Profile) {
        var profile = profile
        profile.focus = nil
        profile.schedule = nil
        profile.usesDisplay = nil
        settings = [:]
        profiles = [profile]
        active = nil
        features = [:]
    }

    public init(reading data: Data) throws {
        guard data.count <= Self.maximumSize, let file = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let format = file["nesos"] as? Int else { throw Failure.notNesos }
        guard format <= Self.format else { throw Failure.tooRecent }
        let known = (file["settings"] as? [String: Any] ?? [:]).filter { Self.travelling.contains($0.key) && Self.isValue($0.value) }
        settings = Dictionary(uniqueKeysWithValues: known.map { ($0.key, Self.limited($0.value, for: $0.key)) })
        let list = (file["profiles"] as? [Any] ?? []).compactMap { item in
            (try? JSONSerialization.data(withJSONObject: [item])).flatMap { try? JSONDecoder().decode([Profile].self, from: $0).first }
        }
        var seen = Set<String>()
        profiles = list.prefix(30).filter { seen.insert($0.id).inserted }.map(\.cleaned)
        active = file["active"] as? String
        features = (file["features"] as? [String: Any] ?? [:]).compactMapValues { value in
            JSONSerialization.isValidJSONObject(value) ? try? JSONSerialization.data(withJSONObject: value) : nil
        }
        guard !settings.isEmpty || !profiles.isEmpty else { throw Failure.notNesos }
    }

    public func data() throws -> Data {
        var file: [String: Any] = ["nesos": Self.format]
        if !settings.isEmpty { file["settings"] = settings }
        file["profiles"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(profiles))
        if let active { file["active"] = active }
        if !features.isEmpty { file["features"] = try features.mapValues { try JSONSerialization.jsonObject(with: $0) } }
        return try JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    /// Replaces the settings of this Mac. Features read theirs when they start: Nesos must open again.
    public func replaceAll(in defaults: UserDefaults = .standard) throws {
        for key in Self.travelling {
            if let value = settings[key] { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
        if !profiles.isEmpty {
            defaults.set(try JSONEncoder().encode(profiles), forKey: "profiles.list")
            defaults.set(active ?? profiles[0].id, forKey: "profiles.active")
            defaults.removeObject(forKey: "profiles.return")
            defaults.removeObject(forKey: "profiles.automatic")
        }
        for (feature, data) in features { defaults.set(data, forKey: Self.pendingKey(FeatureID(feature))) }
    }

    /// What a feature finds at its first start after an import, and removes once it is done with it.
    nonisolated public static func pendingKey(_ feature: FeatureID) -> String { "backup.\(feature.rawValue)" }

    private static func isValue(_ value: Any) -> Bool {
        value is String || value is NSNumber || value is [String] || value is [String: String] || value is [String: Double]
    }

    private static func limited(_ value: Any, for key: String) -> Any {
        guard let range = limits[key], let number = value as? Double else { return value }
        return min(max(number, range.lowerBound), range.upperBound)
    }
}
