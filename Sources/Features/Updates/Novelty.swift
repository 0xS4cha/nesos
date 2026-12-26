import Foundation
import NesosKit

/// Something new worth showing once after an update. Few and short: the release notes have the rest.
struct Novelty: Identifiable, Equatable {
    enum Scene { case companion, copies, shelf, profiles, search }

    let scene: Scene
    /// The version that brought it.
    let version: String
    let title: LocalizedStringResource
    let text: LocalizedStringResource
    /// Its page in Settings.
    let page: FeatureID?

    var id: Scene { scene }

    static let all = [
        Novelty(scene: .companion, version: "0.20.0", title: "A livelier companion",
                text: "It follows the pointer with its eyes, has gestures of its own, and gets hungry with your battery.", page: "companion"),
        Novelty(scene: .copies, version: "0.20.0", title: "Copy, then act",
                text: "Copy a link or an address to open it from the island, or a colour to see it.", page: "clipboard"),
        Novelty(scene: .shelf, version: "0.20.0", title: "A handier shelf",
                text: "Point at a file on the shelf to compress it, convert it or make it lighter.", page: "shelf"),
        Novelty(scene: .profiles, version: "0.20.0", title: "Profiles on their own",
                text: "A profile can turn on at set hours, or as soon as you plug in a display.", page: "profiles"),
        Novelty(scene: .search, version: "0.20.0", title: "Settings you can find",
                text: "Search in Settings now takes you to the setting itself.", page: "general"),
    ]

    /// What came after the last version whose news were seen. The first version with news did not know what came before it:
    /// without `seen`, someone who already used Nesos gets them all.
    static func unseen(since seen: String, in current: String, isNewUser: Bool, among all: [Novelty] = all) -> [Novelty] {
        if seen.isEmpty, isNewUser { return [] }
        return all.filter { isVersion($0.version, after: seen) && !isVersion($0.version, after: current) }
    }

    /// Those of the last version that had some, to see them again.
    static func latest(in current: String, among all: [Novelty] = all) -> [Novelty] {
        let known = all.filter { !isVersion($0.version, after: current) }
        guard let last = known.map(\.version).max(by: { isVersion($1, after: $0) }) else { return [] }
        return known.filter { $0.version == last }
    }

    private static func isVersion(_ version: String, after other: String) -> Bool {
        version.compare(other, options: .numeric) == .orderedDescending
    }
}
