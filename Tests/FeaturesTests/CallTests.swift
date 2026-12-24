@testable import FeatureCalls
import Testing

struct CallTests {
    private func listener(_ process: String?, for app: String? = nil) -> CallMonitor.Listener { .init(process: process, app: app) }

    @Test func dictationIsNotACall() {
        #expect(!CallMonitor.mayBeCall([listener("com.apple.CoreSpeech")]))
        #expect(!CallMonitor.mayBeCall([listener("com.apple.WebKit.GPU", for: "com.apple.Safari")]))
        #expect(!CallMonitor.mayBeCall([listener("com.apple.QuickTimePlayerX", for: "com.apple.QuickTimePlayerX")]))
    }

    @Test func callsAre() {
        #expect(CallMonitor.mayBeCall([listener("com.hnc.Discord.helper.Renderer", for: "com.hnc.Discord")]))
        #expect(CallMonitor.mayBeCall([listener("com.apple.CoreSpeech"), listener("us.zoom.xos", for: "us.zoom.xos")]))
        #expect(CallMonitor.mayBeCall([listener("com.apple.avconferenced")]))
        #expect(CallMonitor.mayBeCall([]))
    }
}
