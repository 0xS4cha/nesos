import AppKit
import SwiftUI

/// A panel that never activates Nesos, and only takes the keyboard while someone types in it.
open class KeyboardPanel: NSPanel, KeyboardBorrower {
    public var typingChanged: (Bool) -> Void = { _ in }
    private var hasKeyboard = false {
        didSet { if hasKeyboard != oldValue { typingChanged(hasKeyboard) } }
    }

    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }

    override open func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    override open var canBecomeKey: Bool { hasKeyboard }
    override open var canBecomeMain: Bool { false }

    public func borrowKeyboard() {
        hasKeyboard = true
        makeKey()
    }

    public func returnKeyboard() {
        guard hasKeyboard else { return }
        let wasKey = isKeyWindow
        hasKeyboard = false
        makeFirstResponder(nil)
        // macOS gives the keyboard back to the app in front when the window that has it goes away. This one must stay,
        // so an invisible one takes it, and goes.
        if wasKey { KeyboardExit().leave() }
    }

    override open func resignKey() {
        super.resignKey()
        guard hasKeyboard else { return }
        hasKeyboard = false
        makeFirstResponder(nil)
    }
}

private final class KeyboardExit: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        alphaValue = 0
        ignoresMouseEvents = true
    }

    override var canBecomeKey: Bool { true }

    func leave() {
        makeKeyAndOrderFront(nil)
        orderOut(nil)
    }
}

/// Buttons answer the first click, though the window is never in front.
public final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override public func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
