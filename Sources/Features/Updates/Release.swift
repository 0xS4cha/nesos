import Foundation
import Sparkle

struct Release: Equatable {
    let version: String
    let highlights: [String]
    let page: URL?

    init(version: String, notes: String, page: URL?) {
        self.version = version
        self.highlights = Self.highlights(of: notes)
        self.page = page
    }

    init(_ item: SUAppcastItem) {
        self.init(version: item.displayVersionString, notes: item.itemDescription ?? "", page: item.infoURL)
    }

    /// The first points of the "New" section, or of the whole notes.
    nonisolated static func highlights(of notes: String) -> [String] {
        let lines = notes.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        let start = lines.firstIndex { $0.hasPrefix("## New") }.map { $0 + 1 } ?? 0
        return lines[start...]
            .filter { $0.hasPrefix("- ") }
            .prefix(3)
            .map { String($0.dropFirst(2)).replacingOccurrences(of: "**", with: "") }
    }
}
