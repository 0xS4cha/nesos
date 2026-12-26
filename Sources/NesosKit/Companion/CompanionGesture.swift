import Foundation

/// A little something of its own, so that two outings are never quite the same.
nonisolated public enum CompanionGesture: CaseIterable, Sendable {
    case yawn, stretch, sneeze, scratch, wink, lookAround
    /// Ways to dance.
    case sway, bounce, nod
    /// Ways to celebrate.
    case hop, flip

    var length: TimeInterval {
        switch self {
        case .yawn: 2
        case .stretch: 1.8
        case .sneeze: 1.7
        case .scratch: 1.6
        case .wink: 1
        case .lookAround: 2.2
        case .sway, .bounce, .nod, .hop, .flip: .infinity
        }
    }

    static let dances: [Self] = [.sway, .bounce, .nod]

    /// What it may do in a mood, and how long after it came out.
    static func choices(for mood: CompanionMood) -> (gestures: [Self], start: TimeInterval) {
        switch mood {
        case .curious: ([.yawn, .stretch, .sneeze, .scratch, .wink, .lookAround], 1.4)
        case .hello: ([.wink, .stretch, .lookAround], 2.2)
        case .typing: ([.yawn, .stretch, .sneeze, .scratch], 3)
        case .watching: ([.yawn, .scratch, .lookAround], 1.6)
        case .listening: (dances, 0)
        case .cheering: ([.hop, .flip], 0)
        case .sleeping, .hiding, .startled, .asking, .eating, .gulping, .hungry, .hot, .calling: ([], 0)
        }
    }

    /// Any but the last one.
    public static func next(for mood: CompanionMood, after last: Self?, pick: ([Self]) -> Self? = { $0.randomElement() }) -> Self? {
        pick(choices(for: mood).gestures.filter { $0 != last })
    }
}
