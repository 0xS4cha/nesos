import NesosKit
import NesosSystem
import Testing

@MainActor
struct FullScreenTests {
    private func display(_ id: String, type: Int) -> [String: Any] {
        ["Display Identifier": id, "Current Space": ["type": type]]
    }

    @Test func readsTheSpaceOfEachDisplay() {
        let displays = [display("A", type: 0), display("B", type: 4)]
        #expect(!FullScreenSpace.isShown(on: "A", in: displays))
        #expect(FullScreenSpace.isShown(on: "B", in: displays))
        #expect(!FullScreenSpace.isShown(on: "C", in: displays))
        #expect(!FullScreenSpace.isShown(on: "A", in: []))
    }

    @Test func displaysThatShareTheirSpacesHaveOneEntry() {
        #expect(FullScreenSpace.isShown(on: "A", in: [display("Main", type: 4)]))
        #expect(!FullScreenSpace.isShown(on: "A", in: [display("Main", type: 0)]))
    }

    @Test func concealsTheClosedIslandOnly() {
        let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)
        #expect(!IslandSettings.hidesInFullScreen.defaultValue)
        #expect(!controller.isConcealed)
        controller.yieldsToFullScreen = true
        #expect(controller.isConcealed)
        controller.expand()
        #expect(!controller.isConcealed)
        controller.collapse()
        #expect(controller.isConcealed)
        controller.isLocked = true
        #expect(!controller.isConcealed)
        controller.isLocked = false
        controller.yieldsToFullScreen = false
        #expect(!controller.isConcealed)
    }
}
