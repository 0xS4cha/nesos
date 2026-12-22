import AppKit
import NesosKit
import SwiftUI

@MainActor
public final class IslandWindowController {
    private let controller: IslandController
    private let host: FeatureHost
    private var panel: IslandPanel?
    private let notchSpace = NotchSpace()
    private lazy var lockPanel = LockScreenPanel(controller: controller, space: notchSpace)
    private var screen: NSScreen?
    private var geometry: NotchGeometry?
    private var style: IslandStyle = .automatic
    private var layoutKey: [String] = []
    private var swipeTravel: CGFloat = 0
    private var eventMonitors: [Any] = []
    private var dragChangeCount = NSPasteboard(name: .drag).changeCount
    private var observers: [any NSObjectProtocol] = []

    public init(controller: IslandController, host: FeatureHost) {
        self.controller = controller
        self.host = host
    }

    public func show() {
        applySettings()
        trackPointer()
        lockPanel.start()
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.layout() }
            },
            center.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.applySettings() }
            },
        ]
    }

    public func hide() {
        eventMonitors.forEach(NSEvent.removeMonitor)
        eventMonitors.removeAll()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        lockPanel.stop()
        panel?.orderOut(nil)
    }

    private func applySettings() {
        let order = IslandSettings.featureOrder.value.split(separator: ",").map { FeatureID(String($0)) }
        if order != controller.featureOrder { controller.featureOrder = order }
        if controller.expandsOnHover != IslandSettings.opensOnHover.value {
            controller.expandsOnHover = IslandSettings.opensOnHover.value
        }
        style = IslandStyle(rawValue: IslandSettings.style.value) ?? .automatic
        let key = [
            style.rawValue,
            IslandSettings.display.value,
            "\(IslandSettings.notchHeightOffset.value)",
            "\(IslandSettings.notchWidthOffset.value)",
            "\(IslandSettings.expandedWidth.value)",
            "\(IslandSettings.expandedHeight.value)",
        ]
        guard key != layoutKey else { return }
        layoutKey = key
        layout()
    }

    private func layout() {
        guard let screen = NotchGeometry.preferredScreen() else { return }
        let geometry = NotchGeometry(screen: screen, style: style)
        let canvas = IslandLayout.canvasSize(in: geometry)
        let frame = NSRect(
            x: screen.frame.midX - canvas.width / 2,
            y: screen.frame.maxY - canvas.height,
            width: canvas.width,
            height: canvas.height
        )
        let panel = self.panel ?? IslandPanel(contentRect: frame)
        panel.setFrame(frame, display: true)
        panel.contentView = IslandHostingView(
            rootView: IslandRootView(controller: controller, host: host, geometry: geometry)
        )
        panel.orderFrontRegardless()
        if self.panel == nil { notchSpace?.adopt(panel) }

        self.panel = panel
        self.screen = screen
        self.geometry = geometry
    }

    private func trackPointer() {
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.handle(event)
        }) {
            eventMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) {
            eventMonitors.append(local)
        }
        if let swipes = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] event in
            self?.handleSwipe(event) ?? event
        }) {
            eventMonitors.append(swipes)
        }
    }

    private func handleSwipe(_ event: NSEvent) -> NSEvent? {
        guard !event.phase.isEmpty else { return event }
        if controller.isExpanded, let panel, let geometry {
            let pointer = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
            let headerBottom = panel.frame.height - geometry.topInset - geometry.headerHeight - 12
            guard pointer.y >= headerBottom else { return event }
        }
        switch event.phase {
        case .began:
            swipeTravel = 0
        case .changed:
            let delta = event.scrollingDeltaY
            swipeTravel += event.isDirectionInvertedFromDevice ? -delta : delta
        case .ended:
            if swipeTravel > 30 {
                controller.swipeUp()
            } else if swipeTravel < -30 {
                controller.swipeDown()
            }
            swipeTravel = 0
        default:
            break
        }
        return event
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            dragChangeCount = NSPasteboard(name: .drag).changeCount
        case .leftMouseUp:
            if controller.isDraggingFiles {
                Task { [controller] in
                    try? await Task.sleep(for: .milliseconds(250))
                    controller.endFileDrag()
                }
            }
        case .leftMouseDragged:
            detectFileDrag()
        default:
            break
        }
        pointerMoved()
    }

    private func detectFileDrag() {
        guard let panel, let screen, let geometry, !(controller.isDraggingFiles && controller.isExpanded) else { return }
        let pasteboard = NSPasteboard(name: .drag)
        guard pasteboard.changeCount != dragChangeCount,
              pasteboard.types?.contains(.fileURL) == true else { return }
        let zone = IslandLayout
            .frame(for: .compact, in: geometry, slotWidth: IslandLayout.compactSlotWidth, screen: screen.frame)
            .insetBy(dx: -60, dy: -40)
        guard zone.contains(NSEvent.mouseLocation) else { return }
        panel.ignoresMouseEvents = false
        controller.beginFileDrag()
    }

    private func pointerMoved() {
        guard let panel, let screen, let geometry else { return }
        let slotWidth = controller.current?.activity.compactWidth ?? IslandLayout.compactSlotWidth
        let mode = (geometry.isFloating || !controller.hidden.isEmpty) && controller.mode == .idle
            ? .compact : controller.mode
        let island = IslandLayout.frame(for: mode, in: geometry, slotWidth: slotWidth, screen: screen.frame)
        let inside = island.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation)
        let onBubble = !inside && controller.mode == .compact && controller.secondary.map { secondary in
            IslandLayout.bubbleFrame(
                in: geometry, slotWidth: slotWidth,
                isOpen: controller.isHoveringBubble && secondary.activity.stop != nil, screen: screen.frame
            ).insetBy(dx: -4, dy: -4).contains(NSEvent.mouseLocation)
        } ?? false
        panel.ignoresMouseEvents = !(inside || onBubble)
        controller.setHoveringBubble(onBubble)
        controller.setHovering(inside)
    }
}
