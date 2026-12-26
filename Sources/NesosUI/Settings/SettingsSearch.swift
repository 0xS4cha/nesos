import NesosKit
import SwiftUI

/// Something of Settings that can be found: a page, and what is on it.
struct SettingsEntry: Identifiable {
    let id: SettingsPane
    let title: String
    let systemImage: String
    let tint: Color
    var summary = ""
    var texts: [String] = []
    var isOff = false
}

struct SettingsHit: Identifiable {
    let entry: SettingsEntry
    /// The settings that match, unless the name of the page says it all.
    let lines: [String]
    /// Whether the search is the name of the page itself.
    var isNamed = false

    var id: SettingsPane { entry.id }
    /// What to show on the page when nothing more precise is chosen.
    var setting: String? { isNamed ? nil : lines.first }
}

enum SettingsSearch {
    static let maximumLines = 3

    /// Texts that are only a part of a row, and the name of that row.
    static let parts: [(text: LocalizedStringResource, row: LocalizedStringResource)] = [
        ("Export…", "Back up the settings"), ("Import…", "Back up the settings"), ("Glass", "Look"), ("Clear History", "History"),
    ]

    static func row(of text: String) -> String {
        parts.first { String(localized: $0.text) == text }.map { String(localized: $0.row) } ?? text
    }

    /// Every word must be found, whatever its case and accents. Names come first, then settings, then descriptions.
    static func hits(for search: String, in entries: [SettingsEntry]) -> [SettingsHit] {
        let words = search.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return [] }
        func matches(_ text: String) -> Bool { words.allSatisfy { text.localizedStandardContains($0) } }
        let found = entries.compactMap { entry -> (rank: Int, hit: SettingsHit)? in
            let lines = Array(entry.texts.filter(matches).prefix(maximumLines))
            let isNamed = matches(entry.title)
            let hit = SettingsHit(entry: entry, lines: lines, isNamed: isNamed)
            if isNamed { return (0, hit) }
            if !lines.isEmpty { return (1, hit) }
            // Words spread over the page, such as "battery warning" for two of its texts.
            return matches(([entry.title, entry.summary] + entry.texts).joined(separator: " ")) ? (2, hit) : nil
        }
        return (0...2).flatMap { rank in found.filter { $0.rank == rank }.map(\.hit) }
    }

    static func entries(host: FeatureHost, shortcuts: ShortcutCenter) -> [SettingsEntry] {
        func texts(_ resources: LocalizedStringResource...) -> [String] { resources.map { String(localized: $0) } }
        let island = [
            SettingsEntry(
                id: .general, title: String(localized: "General"), systemImage: "gearshape.fill", tint: .gray,
                texts: texts(
                    "Open at login", "Show in the menu bar", "Open the island", "Peek first", "Hover delay", "Remember last page",
                    "Hide over full-screen videos", "Open on the lock screen", "Haptic feedback", "Sounds", "Back up the settings", "Export…", "Import…"
                )
            ),
            SettingsEntry(
                id: .profiles, title: String(localized: "Profiles"), systemImage: "person.2.fill", tint: .green,
                summary: String(localized: "Different features and looks for different moments."), texts: texts("New profile", "Automatic profiles", "Follow the Focus of the Mac")
            ),
            SettingsEntry(
                id: .shortcuts, title: String(localized: "Shortcuts"), systemImage: "command", tint: .orange,
                summary: String(localized: "Use the island from the keyboard, in any app."), texts: (shortcuts.builtIn + shortcuts.fromFeatures).map(\.title)
            ),
            SettingsEntry(
                id: .appearance, title: String(localized: "Appearance"), systemImage: "paintbrush.fill", tint: .blue,
                texts: texts(
                    "Look", "Glass", "Widget style", "Position", "Display", "Top-left corner", "Volume and brightness", "Open island size", "Fit to the notch"
                )
            ),
            SettingsEntry(
                id: .pages, title: String(localized: "Pages"), systemImage: "rectangle.stack.fill", tint: .pink,
                summary: String(localized: "What the open island shows, from left to right.")
            ),
            SettingsEntry(
                id: .priority, title: String(localized: "Priority"), systemImage: "list.number", tint: .indigo,
                summary: String(localized: "Which live activity wins the notch.")
            ),
            SettingsEntry(
                id: .permissions, title: String(localized: "Permissions"), systemImage: "hand.raised.fill", tint: .teal, texts: host.permissions.map { String(localized: $0.title) }
            ),
            SettingsEntry(id: .about, title: String(localized: "About"), systemImage: "info", tint: .gray),
        ]
        return island + host.listed.map { feature in
            let descriptor = feature.descriptor
            return SettingsEntry(
                id: .feature(descriptor.id), title: descriptor.name, systemImage: descriptor.systemImage, tint: descriptor.tint,
                summary: descriptor.summary, texts: feature.settingsTexts.map { String(localized: $0) },
                isOff: feature.makeHub(host: host) == nil && !host.isEnabled(descriptor.id)
            )
        }
    }
}
