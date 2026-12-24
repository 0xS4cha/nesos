import AppKit
@testable import NesosUI
import Testing

@MainActor
struct FileDropTests {
    @Test func theTileUnderTheFilesLightsUp() {
        let zone = FileDropZone()
        zone.frames = ["shelf": CGRect(x: 0, y: 0, width: 100, height: 80), "airdrop": CGRect(x: 112, y: 0, width: 100, height: 80)]
        zone.hover(at: CGPoint(x: 50, y: 40))
        #expect(zone.hovered == "shelf")
        zone.hover(at: CGPoint(x: 109, y: 40))
        #expect(zone.hovered == "airdrop")
        zone.hover(at: CGPoint(x: 50, y: 200))
        #expect(zone.hovered == nil)
    }

    /// The island itself is in a Space where macOS offers no drag.
    @Test func theCatcherIsAnOrdinaryWindowThatTakesFiles() {
        let catcher = FileCatcher(frame: CGRect(x: 0, y: 0, width: 10, height: 10), view: FileCatcherView())
        #expect(!catcher.ignoresMouseEvents && catcher.contentView?.registeredDraggedTypes == [.fileURL])
        #expect(catcher.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .fullScreenAuxiliary]))
    }
}
