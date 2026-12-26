import Foundation
@testable import NesosKit
@testable import NesosUI
import SwiftUI
import Testing

@MainActor
struct SettingsSearchTests {
    private let entries = [
        SettingsEntry(id: .general, title: "Général", systemImage: "gear", tint: .gray, texts: ["Ouvrir à l’ouverture de session", "Sons"]),
        SettingsEntry(id: .appearance, title: "Apparence", systemImage: "gear", tint: .gray, texts: ["Volume et luminosité", "Écran"]),
        SettingsEntry(id: .feature("player"), title: "Lecture en cours", systemImage: "gear", tint: .gray, texts: ["Afficher les paroles", "Couleur de la pochette"]),
        SettingsEntry(id: .feature("brightness"), title: "Luminosité", systemImage: "gear", tint: .gray, summary: "Le niveau, à la place de macOS."),
    ]

    private func panes(_ search: String) -> [SettingsPane] { SettingsSearch.hits(for: search, in: entries).map(\.id) }

    @Test func aSettingLeadsToItsPage() {
        let hits = SettingsSearch.hits(for: "paroles", in: entries)
        #expect(hits.map(\.id) == [.feature("player")] && hits[0].lines == ["Afficher les paroles"])
    }

    @Test func theSettingFoundIsShownUnlessThePageIsWhatWasSearched() {
        #expect(SettingsSearch.hits(for: "paroles", in: entries)[0].setting == "Afficher les paroles")
        #expect(SettingsSearch.hits(for: "luminosite", in: entries).map(\.setting) == [nil, "Volume et luminosité"])
        #expect(SettingsSearch.hits(for: "lecture pochette", in: entries)[0].setting == nil)
    }

    @Test func namesComeBeforeSettings() {
        #expect(panes("luminosite") == [.feature("brightness"), .appearance])
        #expect(panes("ECRAN") == [.appearance])
    }

    @Test func wordsCanBeSpread() {
        #expect(panes("lecture pochette") == [.feature("player")])
        #expect(panes("niveau macos") == [.feature("brightness")])
        #expect(panes("   ").isEmpty && panes("xyz").isEmpty)
    }

    /// The search gives the texts of the settings again: they must stay the same.
    /// Away from the main actor: reading all the code would hold up the other tests.
    @Test @concurrent nonisolated func whatFeaturesListIsInTheirSettings() async throws {
        let sources = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources").standardized
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        let codes = try Dictionary(grouping: files, by: { $0.deletingLastPathComponent() }).mapValues { try $0.map { try String(contentsOf: $0, encoding: .utf8) }.joined() }
        let parts = await Dictionary(uniqueKeysWithValues: SettingsSearch.parts.map { ($0.text.key, $0.row.key) })
        var checked = 0
        for (folder, code) in codes {
            // "Discover" is a tab of the widgets, not a row.
            let rows = code.matches(of: /\.findable\("([^"]+)"\)/).map { String($0.output.1) }
            for list in code.matches(of: /settingsTexts: \[LocalizedStringResource\] \{\s*\[([^\]]+)\]|texts: texts\(([^)]+)\)/) {
                for text in (list.1 ?? list.2 ?? "").matches(of: /"[^"]+"/) {
                    let name = text.output.dropFirst().dropLast()
                    let isFindable = name == "Discover" || rows.contains(parts[String(name)] ?? String(name))
                    #expect(isFindable, "\(folder.lastPathComponent) has no row .findable(\(text.output))")
                    checked += 1
                }
            }
        }
        #expect(checked > 40)
    }
}
