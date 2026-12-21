import AppKit

public enum Feedback {
    public static let haptics = Setting(key: "feedback.haptics", default: true)
    public static let sounds = Setting(key: "feedback.sounds", default: false)

    public enum Event {
        case open, close
        case tick
        case alert
    }

    @MainActor
    public static func play(_ event: Event) {
        if haptics.value {
            let pattern: NSHapticFeedbackManager.FeedbackPattern = switch event {
            case .open, .close, .alert: .levelChange
            case .tick: .alignment
            }
            NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        }
        guard sounds.value, let name = soundName(for: event), let sound = NSSound(named: name) else { return }
        sound.volume = 0.25
        sound.play()
    }

    private static func soundName(for event: Event) -> String? {
        switch event {
        case .open: "Pop"
        case .close: "Bottle"
        case .tick: nil
        case .alert: "Glass"
        }
    }
}
