import NesosKit
import NesosSystem
import SwiftUI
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

    @Test func nothingOpensTheIslandInFullScreen() {
        let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)
        #expect(!IslandSettings.hidesInFullScreen.defaultValue)
        controller.expand()
        #expect(controller.isExpanded && !controller.isConcealed)
        controller.yieldsToFullScreen = true
        #expect(controller.isConcealed && !controller.isExpanded)
        controller.present(IslandActivity(key: "question", priority: .critical) { Text("L") } trailing: { Text("R") }, from: "agent")
        controller.expand(on: ActivityID(feature: "agent", key: "question"))
        controller.toggleExpanded()
        controller.swipeDown()
        #expect(!controller.isExpanded)
        controller.yieldsToFullScreen = false
        #expect(controller.current?.id.key == "question")
        controller.expand()
        #expect(controller.isExpanded)
    }

    @Test func theLockScreenKeepsTheIsland() {
        let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)
        controller.yieldsToFullScreen = true
        controller.isLocked = true
        #expect(!controller.isConcealed)
        controller.expand()
        #expect(controller.isExpanded)
        controller.isLocked = false
        #expect(controller.isConcealed && !controller.isExpanded)
    }
}
