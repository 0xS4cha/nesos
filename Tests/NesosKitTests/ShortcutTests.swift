import AppKit
import Carbon.HIToolbox
@testable import NesosSystem
@testable import NesosUI
import Testing

@MainActor
struct ShortcutTests {
    @Test func combosSurviveSaving() {
        let combo = KeyCombo(code: kVK_Space, modifiers: [.control, .option, .capsLock])
        #expect(KeyCombo(combo.text) == combo)
        #expect(combo.label == "⌃⌥␣")
        #expect(KeyCombo("x:1") == nil)
        #expect(KeyCombo("900:0") == nil)
    }

    @Test func bareLettersAreRefused() {
        #expect(!KeyCombo(code: kVK_ANSI_A).isSafe)
        #expect(!KeyCombo(code: kVK_ANSI_A, modifiers: .shift).isSafe)
        #expect(KeyCombo(code: kVK_ANSI_A, modifiers: .command).isSafe)
        #expect(KeyCombo(code: kVK_F5).isSafe)
    }

    @Test func suggestionsDoNotCollide() {
        #expect(ShortcutCenter.suggested["calls.mute"]?.label == "⌃⌥⌘M")
        #expect(Set(ShortcutCenter.suggested.values).count == ShortcutCenter.suggested.count)
        #expect(!ShortcutCenter.suggested.values.contains { !$0.isSafe })
    }

    @Test func focusNamesAreFound() {
        let json: [String: Any] = ["data": [["modeConfigurations": [
            "custom": ["mode": ["modeIdentifier": "custom", "name": "Écriture", "symbolImageName": "pencil"]],
            "com.apple.focus.work": ["mode": ["modeIdentifier": "com.apple.focus.work", "name": "x"]],
        ]]]]
        let modes = FocusMonitor.modes(in: json)
        #expect(modes.count == 2)
        #expect(modes.contains(FocusMode(identifier: "custom", name: "Écriture", systemImage: "pencil")))
        #expect(modes.contains { $0.systemImage == "briefcase.fill" })
    }
}
