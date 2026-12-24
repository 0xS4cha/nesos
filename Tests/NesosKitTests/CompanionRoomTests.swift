import CoreGraphics
@testable import NesosUI
import Testing

struct CompanionRoomTests {
    private func room(_ width: CGFloat, tall: Bool = true, open: Bool, floating: Bool = true) -> CompanionRoom {
        CompanionRoom(width: width, isTall: tall, isOpen: open, isFloating: floating, barHeight: 32)
    }

    @Test func anEmptyRoomDoesNotStickOutOfTheCorner() {
        #expect(room(0, open: true).tuck == 0)
        #expect(room(0, open: true).reach < 0 && room(0, open: false).reach < 0)
    }

    @Test func itStandsApartFromAnOpenFloatingIsland() {
        #expect(room(38, open: true).reach - 38 == IslandLayout.bubbleGap)
        #expect(room(38, open: true).tuck == 0)
    }

    @Test func itIsOneShapeWithTheClosedIslandAndTheNotch() {
        #expect(room(38, tall: false, open: false).reach == 38 && room(38, tall: false, open: false).tuck == 32)
        #expect(room(38, open: true, floating: false).reach == 38 && room(38, open: true, floating: false).tuck == 40)
    }
}
