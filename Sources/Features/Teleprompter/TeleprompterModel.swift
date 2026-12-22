import AVFoundation
import NesosKit
import SwiftUI

@Observable
final class TeleprompterModel {
    enum Phase: Equatable {
        case off
        case countdown(Int)
        case playing
        case paused
    }

    static let script = Setting.feature("teleprompter", "script", default: "")
    static let pace = Setting.feature("teleprompter", "wordsPerMinute", default: 130)
    static let fontSize = Setting.feature("teleprompter", "fontSize", default: 24.0)
    static let followsVoice = Setting.feature("teleprompter", "followsVoice", default: false)
    static let hides = Setting.feature("teleprompter", "hiddenFromCapture", default: true)
    static let paces = 60...260
    static let fontSizes = 18.0...36.0
    static let tint = Color(red: 0.45, green: 0.85, blue: 0.95)

    private(set) var phase = Phase.off
    private(set) var scroll = PromptScroll(duration: 1)
    private(set) var text = ""
    private(set) var isSpeaking = false
    /// The voice was asked for, but the microphone is not allowed: the pace is steady instead.
    private(set) var lacksMicrophone = false

    @ObservationIgnored var context: IslandContext?
    @ObservationIgnored private var words = 0
    @ObservationIgnored private var isHeld = false
    @ObservationIgnored private var counting: Task<Void, Never>?
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var ending: Task<Void, Never>?
    @ObservationIgnored private let levels: () -> AsyncStream<Float>
    @ObservationIgnored private let mayListen: () async -> Bool
    @ObservationIgnored private let second: Duration

    init(
        levels: @escaping () -> AsyncStream<Float> = { VoiceMeter.levels() },
        mayListen: @escaping () async -> Bool = { await AVCaptureDevice.requestAccess(for: .audio) },
        second: Duration = .seconds(1)
    ) {
        self.levels = levels
        self.mayListen = mayListen
        self.second = second
    }

    var isOn: Bool { phase != .off }
    var isFinished: Bool { isOn && scroll.fraction(at: .now) >= 1 }

    /// Starts, pauses or goes on.
    func toggle() {
        switch phase {
        case .off: start(Self.script.value)
        case .countdown: pause()
        case .playing: pause()
        case .paused:
            if isFinished { scroll.move(to: 0, at: .now) }
            play()
        }
    }

    func start(_ script: String) {
        let script = script.trimmingCharacters(in: .whitespacesAndNewlines)
        let count = PromptText.words(in: script)
        guard count > 0 else { return }
        stop()
        text = script
        words = count
        scroll = PromptScroll(duration: PromptText.duration(words: words, perMinute: Self.pace.value))
        present()
        context?.collapseIfIdle()
        phase = .countdown(3)
        counting = Task { [weak self, second] in
            for left in [2, 1, 0] {
                try? await Task.sleep(for: second)
                guard !Task.isCancelled, let self else { return }
                // The count waits for the island to close.
                while self.isHeld, !Task.isCancelled { try? await Task.sleep(for: second / 5) }
                guard !Task.isCancelled else { return }
                if left > 0 { self.phase = .countdown(left) } else { self.play() }
            }
        }
    }

    func stop() {
        counting?.cancel()
        phase = .off
        isHeld = false
        update()
        context?.dismiss("prompt")
    }

    func pause() {
        counting?.cancel()
        phase = .paused
        update()
    }

    private func play() {
        phase = .playing
        update()
    }

    /// The open island covers the text, which waits for it to close.
    func hold(_ held: Bool) {
        guard isOn, held != isHeld else { return }
        isHeld = held
        update()
    }

    func move(to fraction: Double) {
        scroll.move(to: fraction, at: .now)
        update()
    }

    func changePace(by step: Int) {
        Self.pace.value = min(max(Self.pace.value + step, Self.paces.lowerBound), Self.paces.upperBound)
        refresh()
    }

    /// Takes changed settings into account.
    func refresh() {
        guard isOn else { return }
        scroll.setDuration(PromptText.duration(words: words, perMinute: Self.pace.value), at: .now)
        lacksMicrophone = false
        update()
        present()
    }

    private func update() {
        let wantsVoice = Self.followsVoice.value && !lacksMicrophone
        listen(phase == .playing && !isHeld && wantsVoice)
        scroll.setMoving(phase == .playing && !isHeld && (!wantsVoice || isSpeaking) && scroll.fraction(at: .now) < 1, at: .now)
        ending?.cancel()
        guard scroll.isMoving else { return }
        ending = Task { [weak self, left = scroll.remaining(at: .now)] in
            try? await Task.sleep(for: .seconds(left))
            guard !Task.isCancelled else { return }
            self?.pause()
        }
    }

    private func listen(_ on: Bool) {
        guard on else {
            listening?.cancel()
            listening = nil
            isSpeaking = false
            return
        }
        guard listening == nil else { return }
        listening = Task { [weak self, levels, mayListen] in
            guard await mayListen() else {
                guard !Task.isCancelled else { return }
                self?.lacksMicrophone = true
                self?.update()
                return
            }
            var gate = VoiceGate()
            while !Task.isCancelled {
                for await level in levels() {
                    guard !Task.isCancelled, let self else { return }
                    let speaks = gate.isSpeaking(level: level, at: .now)
                    if speaks != self.isSpeaking {
                        self.isSpeaking = speaks
                        self.update()
                    }
                }
                // Another microphone was plugged in, or none is left.
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    private func present() {
        context?.present(.prompt(self, fontSize: CGFloat(Self.fontSize.value), isHidden: Self.hides.value))
    }
}
