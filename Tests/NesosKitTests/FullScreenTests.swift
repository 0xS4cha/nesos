import CoreGraphics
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

    private func window(_ app: pid_t, _ frame: CGRect, layer: Int = 0, alpha: Double = 1) -> [String: Any] {
        [kCGWindowOwnerPID as String: app, kCGWindowLayer as String: layer, kCGWindowAlpha as String: alpha,
         kCGWindowBounds as String: frame.dictionaryRepresentation]
    }

    @Test func aVideoFillsTheScreenAndAPageDoesNot() {
        let screen = CGRect(x: 0, y: 0, width: 2056, height: 1329)
        let video = CGRect(x: 0, y: 39, width: 2056, height: 1290)
        func app(_ windows: [[String: Any]], topInset: CGFloat = 38) -> pid_t? {
            FullScreenVideo.app(filling: screen, topInset: topInset, in: windows)
        }
        let tabs = window(7, CGRect(x: 0, y: 39, width: 2056, height: 124))
        #expect(app([tabs, window(7, video)]) == 7)
        #expect(app([tabs, window(7, CGRect(x: 0, y: 127, width: 2056, height: 1202))]) == nil)
        #expect(app([window(7, CGRect(x: 0, y: 39, width: 1024, height: 1290))]) == nil)
        #expect(app([window(7, video, layer: 27), window(8, video, alpha: 0)]) == nil)
        #expect(app([window(7, video)], topInset: 0) == nil)
        #expect(app([window(7, screen)], topInset: 0) == 7)
        let second = CGRect(x: 2056, y: 0, width: 1920, height: 1080)
        #expect(FullScreenVideo.app(filling: second, topInset: 0, in: [window(7, video), window(8, second)]) == 8)
    }

    @Test func readsWhoKeepsTheDisplayAwake() {
        let assertions: [pid_t: [[String: Any]]] = [
            1: [["AssertType": "PreventUserIdleDisplaySleep"]],
            2: [["AssertType": "NoDisplaySleepAssertion"]],
            3: [["AssertType": "PreventUserIdleSystemSleep"]],
        ]
        #expect([1, 2, 3, 4].map { FullScreenVideo.keepsDisplayAwake($0, in: assertions) } == [true, true, false, false])
    }

    @Test func aPausedVideoIsStillWatched() {
        var video = FullScreenVideo()
        #expect(!video.isWatched(filling: 7) { _ in false })
        #expect(video.isWatched(filling: 7) { $0 == 7 })
        #expect(video.isWatched(filling: 7) { _ in false })
        #expect(!video.isWatched(filling: 8) { _ in false })
        #expect(video.isWatched(filling: 7) { _ in true })
        #expect(!video.isWatched(filling: nil) { _ in true })
        #expect(!video.isWatched(filling: 7) { _ in false })
    }

    @Test func nothingOpensTheIslandOverAVideo() {
        let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)
        #expect(!IslandSettings.hidesOverVideos.defaultValue)
        controller.expand()
        #expect(controller.isExpanded && !controller.isConcealed)
        controller.yieldsToVideo = true
        #expect(controller.isConcealed && !controller.isExpanded)
        controller.present(IslandActivity(key: "question", priority: .critical) { Text("L") } trailing: { Text("R") }, from: "agent")
        controller.expand(on: ActivityID(feature: "agent", key: "question"))
        controller.toggleExpanded()
        controller.swipeDown()
        #expect(!controller.isExpanded)
        controller.yieldsToVideo = false
        #expect(controller.current?.id.key == "question")
        controller.expand()
        #expect(controller.isExpanded)
    }

    @Test func theLockScreenKeepsTheIsland() {
        let controller = IslandController(hoverInDelay: .zero, hoverOutDelay: .zero)
        controller.yieldsToVideo = true
        controller.isLocked = true
        #expect(!controller.isConcealed)
        controller.expand()
        #expect(controller.isExpanded)
        controller.isLocked = false
        #expect(controller.isConcealed && !controller.isExpanded)
    }
}
