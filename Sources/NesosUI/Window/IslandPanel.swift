import AppKit
import NesosKit

final class IslandPanel: KeyboardPanel {
    override init(contentRect: NSRect) {
        super.init(contentRect: contentRect)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        ignoresMouseEvents = true
    }
}
