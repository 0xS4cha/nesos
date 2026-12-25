import AppKit
import SwiftUI

/// A window that only takes the keyboard while someone types in it, and then gives it back.
@MainActor
public protocol KeyboardBorrower: NSWindow {
    func borrowKeyboard()
    func returnKeyboard()
}

public enum IslandKeyboard {
    /// Once the typing led somewhere, the keyboard goes back to the app in front.
    @MainActor
    public static func giveBack() { (NSApplication.shared.keyWindow as? any KeyboardBorrower)?.returnKeyboard() }
}

/// A line to type in, for the open island. A usual `TextField` does not work there: the island never takes the
/// keyboard from the app in front, unless its user clicks this field.
public struct IslandTextField: NSViewRepresentable {
    @Binding private var text: String
    private let placeholder: String
    private let submit: (String) -> Void

    public init(_ placeholder: String, text: Binding<String>, submit: @escaping (String) -> Void) {
        self.placeholder = placeholder
        _text = text
        self.submit = submit
    }

    public func makeCoordinator() -> Coordinator { Coordinator(self) }

    public func makeNSView(context: Context) -> NSTextField {
        let field = BorrowingField()
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.textColor = .white
        field.font = .systemFont(ofSize: 12, weight: .medium)
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    public func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        if field.placeholderString != placeholder {
            field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
                .foregroundColor: NSColor.white.withAlphaComponent(0.4), .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            ])
        }
    }

    @MainActor
    public final class Coordinator: NSObject, NSTextFieldDelegate {
        fileprivate var parent: IslandTextField

        fileprivate init(_ parent: IslandTextField) { self.parent = parent }

        public func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        public func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            switch command {
            case #selector(NSResponder.insertNewline):
                let text = textView.string.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { parent.submit(text) }
                return true
            case #selector(NSResponder.cancelOperation):
                (control.window as? any KeyboardBorrower)?.returnKeyboard()
                return true
            default:
                return false
            }
        }
    }
}

/// VoiceOver and other assistive apps do not click: they talk to the cell.
private final class BorrowingCell: NSTextFieldCell {
    override func setAccessibilityFocused(_ isFocused: Bool) {
        if isFocused, let field = controlView as? BorrowingField { field.focus() } else { super.setAccessibilityFocused(isFocused) }
    }
}

private final class BorrowingField: NSTextField {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        focus()
        super.mouseDown(with: event)
    }

    override class var cellClass: AnyClass? {
        get { BorrowingCell.self }
        set {}
    }

    func focus() {
        guard currentEditor() == nil || window?.isKeyWindow == false else { return }
        (window as? any KeyboardBorrower)?.borrowKeyboard()
        window?.makeFirstResponder(self)
        (currentEditor() as? NSTextView)?.insertionPointColor = .white
    }

    /// These come from the Edit menu, which Nesos does not have while another app is in front.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard let editor = currentEditor(), event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock) == .command
        else { return super.performKeyEquivalent(with: event) }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "v": editor.paste(nil)
        case "c": editor.copy(nil)
        case "x": editor.cut(nil)
        case "a": editor.selectAll(nil)
        case "z": editor.undoManager?.undo()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }
}
