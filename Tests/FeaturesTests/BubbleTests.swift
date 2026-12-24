import AppKit
@testable import FeaturePrivacy
@testable import NesosKit
@testable import NesosUI
import SwiftUI
import Testing

/// What waits beside the island stays inside its circle.
@MainActor
struct BubbleTests {
    @Test func theMicrophoneAndTheCameraFitTogether() {
        let model = PrivacyModel(setMuted: { _ in true })
        _ = model.update(PrivacySnapshot(microphone: true, camera: true))
        #expect(NSHostingView(rootView: PrivacyDots(model: model, size: 9, spacing: 2)).fittingSize.width <= IslandLayout.bubbleSize - 4)
    }

    @Test func whatIsTooWideShrinks() {
        #expect(ShrunkToBubble<EmptyView>.scale(for: 18) == 1)
        for width: CGFloat in [27, 40, 90] {
            #expect(width * ShrunkToBubble<EmptyView>.scale(for: width) <= IslandLayout.bubbleSize - 4)
        }
    }
}
