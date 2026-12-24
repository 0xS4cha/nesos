import AppKit
import NesosKit
import SwiftUI

/// Where the tiles of the island are while files are dragged over it, and the one under the pointer.
@MainActor
@Observable
final class FileDropZone {
    @ObservationIgnored var frames: [String: CGRect] = [:]
    private(set) var hovered: String?

    /// In the coordinates of the island's window, y pointing down. Between two tiles, the closest one counts.
    func hover(at point: CGPoint?) {
        let found = point.flatMap { point in frames.first { $0.value.insetBy(dx: -6, dy: -6).contains(point) }?.key }
        if found != hovered { hovered = found }
    }
}

extension EnvironmentValues {
    @Entry var fileDropZone: FileDropZone?
}

/// macOS never offers a drag to a window of `NotchSpace`: the files would fall through the island. While some are dragged,
/// this window without a drawing takes them in its place, from the Space of the user.
final class FileCatcher: NSPanel {
    init(frame: NSRect, view: FileCatcherView) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        // Said outright, or macOS lets everything through a clear window.
        ignoresMouseEvents = false
        contentView = view
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
}

final class FileCatcherView: NSView {
    /// Whether a drop at this point of the screen would be taken. Nil when the files leave.
    var hovering: (CGPoint?) -> Bool = { _ in false }
    var dropped: ([URL]) -> Bool = { _ in false }
    var ended: () -> Void = {}

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard let window, hovering(window.convertPoint(toScreen: sender.draggingLocation)) else { return [] }
        // The file stays where it was. Some sources only offer something else than a copy.
        let offered = sender.draggingSourceOperationMask
        return offered.contains(.copy) ? .copy : offered.contains(.generic) ? .generic : offered.intersection(.link)
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) { _ = hovering(nil) }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return !urls.isEmpty && dropped(urls)
    }

    override func draggingEnded(_ sender: any NSDraggingInfo) { ended() }
}
