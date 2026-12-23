import AppKit
import NesosKit
import SwiftUI

/// Draws the widgets of the board on the desktop: above its icons, behind every window, on every Space.
final class DesktopWidgets {
    private let model: WidgetsModel
    private(set) var panels: [String: KeyboardPanel] = [:]
    private let pointer: () -> CGPoint
    private var openSettings: (String) -> Void = { _ in }
    private var screens: (any NSObjectProtocol)?
    /// The widget being dragged, and where the pointer took it.
    private var held: (file: String, pointer: CGPoint, origin: CGPoint)?

    private var board: DesktopBoard { model.desktop }

    init(model: WidgetsModel, pointer: @escaping () -> CGPoint = { NSEvent.mouseLocation }) {
        self.model = model
        self.pointer = pointer
    }

    func start(openSettings: @escaping (String) -> Void) {
        self.openSettings = openSettings
        board.didChange = { [weak self] in self?.sync(animated: true) }
        if screens == nil {
            screens = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in MainActor.assumeIsolated { self?.sync() } }
        }
        sync()
    }

    func stop() {
        board.didChange = {}
        if let screens { NotificationCenter.default.removeObserver(screens) }
        screens = nil
        held = nil
        panels.values.forEach { $0.close() }
        panels.removeAll()
    }

    /// Opens, moves and closes the windows so that they match the board.
    func sync(animated: Bool = false) {
        // A drag that macOS cut short never says that it ended.
        if let held, NSEvent.pressedMouseButtons & 1 == 0 { return drop(held.file) }
        let frames = frames()
        for (file, panel) in panels where frames[file] == nil {
            panel.close()
            panels[file] = nil
        }
        for (file, frame) in frames where held?.file != file {
            if let panel = panels[file] {
                guard panel.frame != frame else { continue }
                if animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    NSAnimationContext.runAnimationGroup {
                        $0.duration = 0.2
                        $0.timingFunction = CAMediaTimingFunction(name: .easeOut)
                        panel.animator().setFrame(frame, display: true)
                    }
                } else {
                    panel.setFrame(frame, display: true)
                }
            } else {
                panels[file] = open(file, in: frame)
            }
        }
    }

    private func open(_ file: String, in frame: NSRect) -> KeyboardPanel {
        let panel = KeyboardPanel(contentRect: frame)
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.title = model.library.cards[file]?.card().name ?? file
        let view = FirstClickHostingView(rootView: DesktopWidgetView(
            model: model, file: file,
            settings: { [weak self] in self?.openSettings(file) },
            drag: { [weak self] in self?.drag(file, by: $0) }, drop: { [weak self] in self?.drop(file) }
        ))
        view.sizingOptions = []
        panel.contentView = view
        panel.orderFrontRegardless()
        return panel
    }

    // MARK: Places

    private func frames() -> [String: NSRect] {
        let running = Set(model.pages.map(\.id))
        let places = board.places.filter { running.contains($0.file) }
        guard !places.isEmpty, let main = NSScreen.screens.first else { return [:] }
        var result: [String: NSRect] = [:]
        var taken: [CGRect] = []
        for place in places {
            guard let screen = NSScreen.with(id: place.screen) else { continue }
            let frame = DesktopGrid.clamped(place.frame, area: screen.visibleFrame.size)
            if screen == main { taken.append(frame) }
            result[place.file] = screen.fromTop(frame)
        }
        // Their display is unplugged. The board is left as it is, so that they go back with it.
        for place in places where result[place.file] == nil {
            let origin = DesktopGrid.free(place.size.points, near: place.frame.origin, others: taken, area: main.visibleFrame.size)
            let frame = CGRect(origin: origin, size: place.size.points)
            taken.append(frame)
            result[place.file] = main.fromTop(frame)
        }
        return result
    }

    /// The window moves under the gesture, so only its first distance counts: the pointer tells the rest.
    private func drag(_ file: String, by distance: CGSize) {
        guard let panel = panels[file] else { return }
        let pointer = pointer()
        if held?.file != file { held = (file, CGPoint(x: pointer.x - distance.width, y: pointer.y + distance.height), panel.frame.origin) }
        guard let held else { return }
        panel.setFrameOrigin(CGPoint(x: held.origin.x + pointer.x - held.pointer.x, y: held.origin.y + pointer.y - held.pointer.y))
    }

    private func drop(_ file: String) {
        guard held?.file == file, let panel = panels[file] else { return }
        held = nil
        let center = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? panel.screen ?? NSScreen.screens.first else { return sync(animated: true) }
        let others = panels.filter { $0.key != file && $0.value.screen == screen }.map { screen.toTop($0.value.frame) }
        let area = screen.visibleFrame.size
        let snapped = DesktopGrid.snapped(screen.toTop(panel.frame), others: others, area: area)
        board.move(file, to: DesktopGrid.settled(snapped, others: others, area: area), screen: screen.id)
        // Dropped where it was, the board has nothing new to say.
        sync(animated: true)
        Feedback.play(.tick)
    }
}

extension NSScreen {
    /// Stays the same when displays are unplugged and plugged back, unlike their number.
    var id: String {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else { return localizedName }
        return CFUUIDCreateString(nil, uuid) as String
    }

    static func with(id: String) -> NSScreen? { screens.first { $0.id == id } }

    fileprivate func fromTop(_ frame: CGRect) -> NSRect {
        NSRect(x: visibleFrame.minX + frame.minX, y: visibleFrame.maxY - frame.maxY, width: frame.width, height: frame.height)
    }

    fileprivate func toTop(_ frame: NSRect) -> CGRect {
        CGRect(x: frame.minX - visibleFrame.minX, y: visibleFrame.maxY - frame.maxY, width: frame.width, height: frame.height)
    }
}
