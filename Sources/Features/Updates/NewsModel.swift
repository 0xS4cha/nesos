import Foundation
import NesosKit

/// Shows what is new, once, after an update.
@Observable
final class NewsModel {
    static let seen = Setting.feature("updates", "seenVersion", default: "")

    private(set) var novelties: [Novelty] = []
    var index = 0
    /// Observed: Settings can be open before the feature runs.
    var context: IslandContext?

    var current: Novelty? { novelties.indices.contains(index) ? novelties[index] : nil }
    var isLast: Bool { index >= novelties.count - 1 }

    func start(version: String?, isNewUser: Bool) {
        guard let version else { return }
        let news = Novelty.unseen(since: Self.seen.value, in: version, isNewUser: isNewUser)
        // Until the card is open, the next start shows it again.
        if news.isEmpty { Self.seen.value = version } else { show(news) }
    }

    func show(_ news: [Novelty]) {
        guard !news.isEmpty else { return }
        novelties = news
        index = 0
        context?.present(.news(self))
        context?.expand(on: "news")
    }

    func markSeen(version: String?) {
        if let version { Self.seen.value = version }
    }

    func next() {
        if isLast { close() } else { index += 1 }
    }

    func openSettings() {
        guard let page = current?.page else { return }
        context?.openSettings(page: page)
    }

    func close() {
        context?.dismiss("news")
        context?.collapseIfIdle()
    }
}
