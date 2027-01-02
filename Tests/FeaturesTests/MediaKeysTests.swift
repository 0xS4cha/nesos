@testable import FeatureMediaKeys
import Testing

@MainActor
struct AccessCardTests {
    @Test func asksWhenTheAccessIsGone() {
        #expect(MediaKeysFeature.shouldAsk(isTrusted: false, hadAccess: true, hasAsked: true))
        #expect(MediaKeysFeature.shouldAsk(isTrusted: false, hadAccess: false, hasAsked: false))
        #expect(!MediaKeysFeature.shouldAsk(isTrusted: false, hadAccess: false, hasAsked: true))
        #expect(!MediaKeysFeature.shouldAsk(isTrusted: true, hadAccess: true, hasAsked: false))
    }
}
