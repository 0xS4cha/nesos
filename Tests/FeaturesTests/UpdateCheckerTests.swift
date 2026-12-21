@testable import FeatureUpdates
import Testing

struct UpdateCheckerTests {
    @Test func comparesVersions() {
        #expect(UpdateChecker.isNewer("0.1.2", than: "0.1.1"))
        #expect(UpdateChecker.isNewer("0.2", than: "0.1.9"))
        #expect(UpdateChecker.isNewer("1.0.0", than: "0.9.12"))
        #expect(!UpdateChecker.isNewer("0.1.1", than: "0.1.1"))
        #expect(!UpdateChecker.isNewer("0.1", than: "0.1.0"))
        #expect(!UpdateChecker.isNewer("0.1.0", than: "0.1.1"))
    }

    @Test func readsTags() {
        #expect(UpdateChecker.version(fromTag: "v0.1.1") == "0.1.1")
        #expect(UpdateChecker.version(fromTag: "0.2.0") == "0.2.0")
    }
}
