@testable import FeatureBrightness
import Testing

struct BrightnessChangesTests {
    private let start = ContinuousClock.now

    /// Which of the values, each with its time in milliseconds, would show.
    private func shown(_ values: [(Double, Int)], from first: Double = 0.5) -> [Double] {
        var changes = BrightnessChanges(start: first)
        return values.filter { changes.isDeliberate($0.0, at: start + .milliseconds($0.1)) }.map(\.0)
    }

    @Test func aStepOfTheKeysShows() {
        #expect(shown([(0.5 + 1.0 / 16, 1000)]) == [0.5 + 1.0 / 16])
        #expect(shown([(0.5 + 1.0 / 64, 1000), (0.5, 3000)]) == [0.5 + 1.0 / 64, 0.5])
    }

    @Test func aGlideShows() {
        let glide = (1...10).map { (0.5 + Double($0) * 0.00625, 1000 + $0 * 16) }
        #expect(shown(glide).last == glide.last?.0)
    }

    @Test(arguments: [16, 100, 400, 1000]) func automaticBrightnessStaysQuiet(interval: Int) {
        let drift = (1...200).map { (0.5 - Double($0 * interval) / 1000 * 0.01, $0 * interval) }.filter { $0.0 > 0 }
        #expect(shown(drift).isEmpty)
    }
}
