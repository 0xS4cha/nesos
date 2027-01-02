/// Tells a change someone makes from the slow drift of automatic brightness, which macOS does not show either.
nonisolated struct BrightnessChanges {
    /// A little under the smallest step of the keys, 1/64. The drift moves by about 1 % a second.
    static let minimumStep = 0.9 / 64
    static let window = Duration.milliseconds(300)

    private var recent: [(value: Double, time: ContinuousClock.Instant)] = []
    /// The last value from before the window.
    private var settled: Double?

    init(start: Double?) { settled = start }

    mutating func isDeliberate(_ value: Double, at time: ContinuousClock.Instant) -> Bool {
        while let first = recent.first, time - first.time > Self.window {
            settled = first.value
            recent.removeFirst()
        }
        defer { recent.append((value, time)) }
        return ([settled].compactMap(\.self) + recent.map(\.value)).contains { abs($0 - value) >= Self.minimumStep }
    }
}
