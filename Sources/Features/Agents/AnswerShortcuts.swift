import AppKit
import Carbon.HIToolbox
import NesosSystem

/// ⌃⌥⌘↩ allows and ⌃⌥⌘⌫ denies. The keys are taken only while a permission card is on screen.
@MainActor
final class AnswerShortcuts {
    static let allow = "⌃⌥⌘↩"
    static let deny = "⌃⌥⌘⌫"

    private var keys: [HotKey] = []

    func start(_ action: @escaping (_ allows: Bool) -> Void) {
        keys = [(kVK_Return, true), (kVK_Delete, false)].compactMap { code, allows in
            HotKey(KeyCombo(code: code, modifiers: [.control, .option, .command])) { action(allows) }
        }
    }

    func stop() {
        keys = []
    }
}
