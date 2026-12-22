import AppKit
import NesosKit
import SwiftUI

final class IslandPanel: NSPanel, KeyboardBorrower {
    var typingChanged: (Bool) -> Void = { _ in }
    private var hasKeyboard = false {
        didSet { if hasKeyboard != oldValue { typingChanged(hasKeyboard) } }
    }

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        hidesOnDeactivate = false
        ignoresMouseEvents = true
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    override var canBecomeKey: Bool { hasKeyboard }
    override var canBecomeMain: Bool { false }

    func borrowKeyboard() {
        hasKeyboard = true
        makeKey()
    }

    func returnKeyboard() {
        guard hasKeyboard else { return }
        let wasKey = isKeyWindow
        hasKeyboard = false
        makeFirstResponder(nil)
        // macOS gives the keyboard back to the app in front when the window that has it goes away. The island must stay,
        // so an invisible one takes it, and goes.
        if wasKey { KeyboardExit().leave() }
    }

    override func resignKey() {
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

final class IslandHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
