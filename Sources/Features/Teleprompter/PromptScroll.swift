import Foundation

/// Where the text is, without a clock of its own: 0 is the first line, 1 the last.
nonisolated struct PromptScroll: Equatable {
    private var origin = 0.0
    private(set) var since: Date?
    private(set) var duration: TimeInterval

    init(duration: TimeInterval) {
        self.duration = max(duration, 1)
    }

    var isMoving: Bool { since != nil }

    func fraction(at now: Date) -> Double {
        guard let since else { return origin }
        return min(origin + max(now.timeIntervalSince(since), 0) / duration, 1)
    }

    func remaining(at now: Date) -> TimeInterval { (1 - fraction(at: now)) * duration }

    mutating func setMoving(_ moving: Bool, at now: Date) {
        guard moving != isMoving else { return }
        origin = fraction(at: now)
        since = moving ? now : nil
    }

    /// Changes the pace, not the place.
    mutating func setDuration(_ new: TimeInterval, at now: Date) {
        origin = fraction(at: now)
        if isMoving { since = now }
        duration = max(new, 1)
    }

    mutating func move(to fraction: Double, at now: Date) {
        origin = min(max(fraction, 0), 1)
        if isMoving { since = now }
    }
}

nonisolated enum PromptText {
    static func words(in text: String) -> Int {
        var count = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in count += 1 }
        return count
    }

    static func duration(words: Int, perMinute: Int) -> TimeInterval {
        Double(words) / Double(max(perMinute, 1)) * 60
    }
}
