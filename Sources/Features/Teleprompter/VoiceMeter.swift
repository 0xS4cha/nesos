import AVFoundation

/// Tells speech from silence by its level alone, against the noise of the room.
nonisolated struct VoiceGate {
    /// Long enough for the pause between two sentences.
    static let hold: TimeInterval = 0.7

    private var noise: Float = -50
    private var lastVoice: Date?

    mutating func isSpeaking(level: Float, at now: Date) -> Bool {
        let level = max(level, -90)
        // Quick to find a quieter room, slow to take a voice for noise.
        noise += (level - noise) * (level < noise ? 0.3 : 0.005)
        if level > max(noise + 10, -48) { lastVoice = now }
        return lastVoice.map { now.timeIntervalSince($0) < Self.hold } ?? false
    }
}

/// The level of the microphone. The sound itself is neither kept nor sent.
nonisolated enum VoiceMeter {
    /// In decibels, about ten times a second. Ends when the microphone changes or goes away.
    static func levels() -> AsyncStream<Float> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let engine = AVAudioEngine()
            let format = engine.inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { return continuation.finish() }
            engine.inputNode.installTap(onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: format) { buffer, _ in
                continuation.yield(level(of: buffer))
            }
            let change = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { _ in
                continuation.finish()
            }
            let session = Session(engine: engine, observer: change)
            continuation.onTermination = { _ in session.stop() }
            do { try engine.start() } catch { continuation.finish() }
        }
    }

    private static func level(of buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return -90 }
        var sum: Float = 0
        for index in 0..<Int(buffer.frameLength) { sum += samples[index] * samples[index] }
        return 10 * log10(max(sum / Float(buffer.frameLength), 1e-9))
    }

    private final class Session: @unchecked Sendable {
        let engine: AVAudioEngine
        let observer: any NSObjectProtocol

        init(engine: AVAudioEngine, observer: any NSObjectProtocol) {
            self.engine = engine
            self.observer = observer
        }

        func stop() {
            NotificationCenter.default.removeObserver(observer)
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
    }
}
