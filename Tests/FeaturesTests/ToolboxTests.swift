@testable import FeatureStats
@testable import FeatureToolbox
import Foundation
import Testing

struct ColorFormatTests {
    @Test func formatsColours() {
        #expect(ColorPickerModel.formatted("#FF8000", as: .hex) == "#FF8000")
        #expect(ColorPickerModel.formatted("#FF8000", as: .rgb) == "rgb(255, 128, 0)")
        #expect(ColorPickerModel.formatted("#FF8000", as: .hsl) == "hsl(30, 100%, 50%)")
        #expect(ColorPickerModel.formatted("#808080", as: .hsl) == "hsl(0, 0%, 50%)")
        #expect(ColorPickerModel.formatted("nope", as: .rgb) == "nope")
    }
}

struct StatsSamplerTests {
    @Test func samplesPlausibleValues() async throws {
        var sampler = StatsSampler()
        _ = sampler.sample()
        try await Task.sleep(for: .milliseconds(300))
        let sample = sampler.sample()
        #expect((0...1).contains(sample.cpu))
        #expect(sample.memoryUsed > 0 && sample.memoryUsed < sample.memoryTotal)
        #expect(sample.diskTotal > sample.diskFree && sample.diskFree > 0)
        #expect(sample.download >= 0 && sample.upload >= 0)
    }
}
