import AppKit
@testable import FeatureMirror
@testable import FeatureTeleprompter
import Foundation
import NesosKit
import SwiftUI
import Testing

struct PromptScrollTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)
    private func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    @Test func movesPausesAndEnds() {
        var scroll = PromptScroll(duration: 100)
        scroll.setMoving(true, at: start)
        #expect(scroll.fraction(at: at(25)) == 0.25)
        scroll.setMoving(false, at: at(25))
        #expect(scroll.fraction(at: at(90)) == 0.25)
        scroll.setMoving(true, at: at(90))
        #expect(scroll.fraction(at: at(140)) == 0.75)
        #expect(scroll.remaining(at: at(140)) == 25)
        #expect(scroll.fraction(at: at(1000)) == 1)
    }

    @Test func aNewPaceKeepsThePlace() {
        var scroll = PromptScroll(duration: 100)
        scroll.setMoving(true, at: start)
        scroll.setDuration(50, at: at(50))
        #expect(scroll.fraction(at: at(50)) == 0.5)
        #expect(scroll.fraction(at: at(75)) == 1)
        scroll.move(to: -3, at: at(80))
        #expect(scroll.fraction(at: at(80)) == 0)
    }

    @Test func countsWords() {
        #expect(PromptText.words(in: "Bonjour à tous, c'est parti !\n\n  Merci. ") >= 5)
        #expect(PromptText.words(in: " \n … ") == 0)
        #expect(PromptText.duration(words: 260, perMinute: 130) == 120)
    }

    @MainActor @Test func breaksLinesWithoutLosingWords() {
        let text = "One two three four five six seven eight nine ten.\r\n\r\nEleven, twelve " + String(repeating: "x", count: 200)
        let lines = PromptLinesView.lines(of: text, font: .systemFont(ofSize: 24), width: 200, lineHeight: 30)
        let squeeze = { (text: String) in text.filter { !$0.isWhitespace } }
        #expect(squeeze(lines.map(\.text).joined()) == squeeze(text))
        #expect(lines[0].top == 0 && lines[1].top == 30)
        #expect(zip(lines, lines.dropFirst()).contains { $1.top - $0.top == 45 }, "an empty line is a short pause")
        #expect(PromptLinesView.lines(of: "", font: .systemFont(ofSize: 24), width: 200, lineHeight: 30).isEmpty)
    }
}

struct VoiceGateTests {
    private func run(_ levels: [Float], gate: inout VoiceGate, from start: Double = 0) -> [Bool] {
        levels.enumerated().map { gate.isSpeaking(level: $1, at: Date(timeIntervalSinceReferenceDate: start + Double($0) / 10)) }
    }

    @Test func opensOnAVoiceAndClosesAfterAPause() {
        var gate = VoiceGate()
        #expect(!run(Array(repeating: -62, count: 30), gate: &gate).contains(true))
        #expect(run(Array(repeating: -30, count: 10), gate: &gate, from: 3).allSatisfy { $0 })
        let quiet = run(Array(repeating: -62, count: 12), gate: &gate, from: 4)
        #expect(quiet[0] && quiet[4], "a breath does not stop it")
        #expect(!quiet[11])
    }

    @Test func aNoisyRoomIsNotAVoice() {
        var gate = VoiceGate()
        _ = run(Array(repeating: -36, count: 600), gate: &gate)
        #expect(!run(Array(repeating: -36, count: 20), gate: &gate, from: 60).contains(true))
        #expect(run([-18, -20], gate: &gate, from: 62).allSatisfy { $0 })
    }

    @Test func aLongSpeechStaysAVoice() {
        var gate = VoiceGate()
        let speech = (0..<1200).map { Float($0 % 8 == 7 ? -52 : -28) }
        #expect(run(speech, gate: &gate).allSatisfy { $0 })
    }
}

@MainActor
@Suite(.serialized)
struct TeleprompterModelTests {
    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        return condition()
    }

    @Test func countsDownThenWaitsWhileTheIslandIsOpen() async {
        let controller = IslandController()
        let model = TeleprompterModel(second: .milliseconds(10))
        model.context = IslandContext(featureID: "teleprompter", sink: controller)
        model.start("  \n ")
        #expect(!model.isOn, "nothing to read")
        model.start(String(repeating: "word ", count: 500))
        #expect(model.phase == .countdown(3) && !model.scroll.isMoving)
        #expect(controller.current?.activity.banner != nil)
        #expect(await eventually { model.phase == .playing })
        #expect(model.scroll.isMoving)
        model.hold(true)
        #expect(!model.scroll.isMoving && model.phase == .playing)
        model.hold(false)
        #expect(model.scroll.isMoving)
        model.toggle()
        #expect(model.phase == .paused && !model.scroll.isMoving)
        model.stop()
        #expect(controller.current == nil && !controller.hidesFromCapture)
    }

    @Test func followsTheVoiceOrGoesOnWithoutMicrophone() async {
        TeleprompterModel.followsVoice.value = true
        defer { UserDefaults.standard.removeObject(forKey: TeleprompterModel.followsVoice.key) }
        let (levels, send) = AsyncStream<Float>.makeStream()
        let model = TeleprompterModel(levels: { levels }, mayListen: { true }, second: .milliseconds(5))
        model.start(String(repeating: "word ", count: 500))
        #expect(await eventually { model.phase == .playing })
        #expect(!model.scroll.isMoving, "waits for a voice")
        send.yield(-20)
        #expect(await eventually { model.scroll.isMoving })
        model.stop()

        let refused = TeleprompterModel(levels: { AsyncStream { $0.finish() } }, mayListen: { false }, second: .milliseconds(5))
        refused.start(String(repeating: "word ", count: 500))
        #expect(await eventually { refused.scroll.isMoving })
        #expect(refused.lacksMicrophone)
        refused.stop()
    }

    @Test func alertsDoNotHideTheText() {
        let controller = IslandController()
        controller.featureOrder = ["volume", "teleprompter"]
        controller.present(IslandActivity(key: "text") {} trailing: {}.banner(width: 400, height: 90) {}.hiddenFromCapture(), from: "teleprompter")
        controller.present(IslandActivity(key: "level", priority: .critical) {} trailing: {}, from: "volume")
        #expect(controller.current?.id.feature == "teleprompter")
        #expect(controller.secondary?.id.feature == "volume")
        #expect(controller.hidesFromCapture)
    }
}

@MainActor
struct MirrorTests {
    @Test func theCameraNeverStaysOnBehindAClosedIsland() async {
        var isOn = false
        let (gate, open) = AsyncStream<Void>.makeStream()
        let model = MirrorModel(mayLook: { true }, turnOn: {
            for await _ in gate { break }
            isOn = true
            return true
        }, turnOff: { isOn = false })
        model.open()
        await Task.yield()
        model.close()
        #expect(!model.isOpen)
        open.yield()
        try? await Task.sleep(for: .milliseconds(60))
        #expect(!isOn && !model.isOpen, "closed while the camera was starting")

        let quick = MirrorModel(mayLook: { true }, turnOn: { isOn = true; return true }, turnOff: { isOn = false })
        quick.open()
        for _ in 0..<100 where quick.state != .on { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(quick.state == .on && isOn)
        quick.close()
        #expect(!isOn)
    }

    @Test func saysWhenItMayNotLook() async {
        let model = MirrorModel(mayLook: { false }, turnOn: { true }, turnOff: {})
        model.open()
        for _ in 0..<100 where model.state != .denied { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(model.state == .denied)
    }
}
