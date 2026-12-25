import Foundation

/// The widgets in a file of settings. Scripts are not in it: those of the gallery are downloaded again, as reviewed,
/// and the user's own stay in their folder. Neither are the answers marked secret, which never leave the keychain.
nonisolated struct WidgetsBackup: Codable, Equatable, Sendable {
    /// Those of the gallery, by file name, with their identifier there.
    var gallery: [String: String] = [:]
    var active: [String] = []
    var answers: [String: [String: String]] = [:]
    var pinned: String?
    var muted: [String] = []
    var desktop: [DesktopPlace] = []

    var isEmpty: Bool { self == WidgetsBackup() }
}

extension WidgetsModel {
    var backup: WidgetsBackup {
        let listed = library.cards.filter { installed[$0.key] != nil }
        return WidgetsBackup(
            gallery: listed.mapValues(\.id), active: active.sorted(),
            answers: library.answers.compactMapValues { $0 }.reduce(into: [:]) { result, item in
                let open = Set(options(of: item.key).filter { $0.type != .secret }.map(\.id))
                let answers = item.value.filter { open.contains($0.key) }
                if !answers.isEmpty { result[item.key] = answers }
            },
            pinned: pinned, muted: muted.sorted(), desktop: desktop.places
        )
    }

    /// Puts back what the file has, and leaves alone the widgets it does not know. False when the gallery could not be
    /// reached: to try again later.
    func restore(_ backup: WidgetsBackup, download: (GalleryWidget) async throws(GalleryFailure) -> Data) async -> Bool {
        let missing = backup.gallery.filter { file, _ in installed[file] == nil }
        if !missing.isEmpty {
            if listed == nil { try? await loadGallery() }
            guard let listed else { return false }
            for widget in listed where missing[widget.file] == widget.id {
                do {
                    try install(widget, script: try await download(widget))
                } catch GalleryFailure.unavailable {
                    return false
                } catch {
                    // Changed since, or a script of the user has this name: the others can still come.
                    continue
                }
            }
        }
        scan()
        let here = Set(scripts.map(\.id))
        for (file, answers) in backup.answers {
            for option in options(of: file) where option.type != .secret {
                if let answer = answers[option.id] { setAnswer(answer, to: option, of: file) }
            }
        }
        for file in backup.gallery.keys where here.contains(file) { setActive(file, backup.active.contains(file)) }
        // A script of the user is only turned on if it was on, never because of a file from elsewhere.
        if let pinned = backup.pinned, here.contains(pinned) { setPinned(pinned) }
        for file in backup.muted where here.contains(file) { setMuted(file, true) }
        desktop.restore(backup.desktop.filter { here.contains($0.file) })
        return true
    }
}
