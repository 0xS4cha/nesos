import AppKit
import NesosKit
import NesosSystem
import SwiftUI

@MainActor
public final class IslandWindowController {
    private let controller: IslandController
    private let host: FeatureHost
    private var panel: IslandPanel?
    private let notchSpace = NotchSpace()
    private lazy var lockPanel = LockScreenPanel(controller: controller, host: host, space: notchSpace)
    private var screen: NSScreen?
    private var geometry: NotchGeometry?
    private var style: IslandStyle = .automatic
    private var layoutKey: [String] = []
    private var swipe = IslandSwipe()
    private var isSwipeOnIsland = false
    private var armed: IslandSwipe.Outcome?
    private var eventMonitors: [Any] = []
    private var isPointerNear = true
    private var isFollowingController = false
    private var dragChangeCount = NSPasteboard(name: .drag).changeCount
    private var observers: [any NSObjectProtocol] = []
    private var video = FullScreenVideo()
    private var videoWatch: Task<Void, Never>?
    private var spaceObserver: (any NSObjectProtocol)?
    private let dropZone = FileDropZone()
    private var catcher: FileCatcher?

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
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkFullScreen() }
        }
    }

    public func hide() {
        eventMonitors.forEach(NSEvent.removeMonitor)
        eventMonitors.removeAll()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        spaceObserver.map(NSWorkspace.shared.notificationCenter.removeObserver)
        spaceObserver = nil
        videoWatch?.cancel()
        lockPanel.stop()
        panel?.orderOut(nil)
    }

    private func applySettings() {
        let order = IslandSettings.featureOrder.value.split(separator: ",").map { FeatureID(String($0)) }
        if order != controller.featureOrder { controller.featureOrder = order }
        if controller.expandsOnHover != IslandSettings.opensOnHover.value {
            controller.expandsOnHover = IslandSettings.opensOnHover.value
        }
        controller.peekTime = IslandSettings.peeks.value ? .milliseconds(400) : nil
        style = IslandStyle(rawValue: IslandSettings.style.value) ?? .automatic
        let key = [
            style.rawValue,
            IslandSettings.display.value,
            "\(IslandSettings.notchHeightOffset.value)",
            "\(IslandSettings.notchWidthOffset.value)",
            "\(IslandSettings.expandedWidth.value)",
            "\(IslandSettings.expandedHeight.value)",
        ]
        guard key != layoutKey else {
            checkFullScreen()
            return
        }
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
        panel.typingChanged = { [controller] in controller.isTyping = $0 }
        panel.setFrame(frame, display: true)
        panel.contentView = FirstClickHostingView(
            rootView: IslandRootView(controller: controller, host: host, geometry: geometry).environment(\.fileDropZone, dropZone)
        )
        panel.orderFrontRegardless()
        if self.panel == nil { notchSpace?.adopt(panel) }

        self.panel = panel
        hideFromCapture()
        self.screen = screen
        self.geometry = geometry
        checkFullScreen()
        if !isFollowingController {
            isFollowingController = true
            returnKeyboardOnClose()
            conceal()
        }
        controller.companion.origin = CGPoint(x: screen.frame.midX, y: screen.frame.maxY - geometry.topInset)
    }

    private func returnKeyboardOnClose() {
        let isExpanded = withObservationTracking { controller.isExpanded } onChange: { [weak self] in
            Task { @MainActor in self?.returnKeyboardOnClose() }
        }
        if !isExpanded { panel?.returnKeyboard() }
    }

    /// Follows what the activities ask for.
    private func hideFromCapture() {
        let isHidden = withObservationTracking { controller.hidesFromCapture } onChange: { [weak self] in
            Task { @MainActor in self?.hideFromCapture() }
        }
        let sharing: NSWindow.SharingType = isHidden ? .none : .readOnly
        if panel?.sharingType != sharing { panel?.sharingType = sharing }
    }

    /// Nothing tells when a video starts or fills the screen, so a full-screen Space is looked at every second.
    private func checkFullScreen() {
        videoWatch?.cancel()
        guard IslandSettings.hidesOverVideos.value, let screen, let display = screen.displayID, FullScreenSpace.isShown(on: display) else {
            video = FullScreenVideo()
            yieldToVideo(false)
            return
        }
        let topInset = screen.safeAreaInsets.top
        videoWatch = Task { [weak self] in
            while !Task.isCancelled, let self {
                yieldToVideo(video.isWatched(on: display, topInset: topInset))
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func yieldToVideo(_ yields: Bool) {
        if controller.yieldsToVideo != yields { controller.yieldsToVideo = yields }
    }

    /// The panel stays in place, transparent: ordered out, it would have to join its Space again.
    private func conceal() {
        let isConcealed = withObservationTracking { controller.isConcealed } onChange: { [weak self] in
            Task { @MainActor in self?.conceal() }
        }
        guard let panel else { return }
        if isConcealed {
            panel.ignoresMouseEvents = true
            controller.setHoveringBubble(false)
            controller.setHovering(false)
        }
        let alpha: CGFloat = isConcealed ? 0 : 1
        NSAnimationContext.runAnimationGroup { context in
            context.duration = isConcealed ? 0 : 0.2
            panel.animator().alphaValue = alpha
        }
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
            guard let self else { return event }
            handleSwipe(event, onIsland: panel != nil && event.window === panel)
            return event
        }) {
            eventMonitors.append(swipes)
        }
    }

    func handleSwipe(_ event: NSEvent, onIsland: Bool) {
        guard !event.phase.isEmpty else { return }
        // Settings scrolls too. Where the fingers start decides, as the island can shrink away from under the pointer.
        if event.phase == .began { isSwipeOnIsland = onIsland }
        guard isSwipeOnIsland else { return }
        if controller.isExpanded, let panel, let geometry {
            let pointer = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
            let headerBottom = panel.frame.height - geometry.topInset - geometry.headerHeight - 12
            guard pointer.y >= headerBottom else { return }
        }
        let time = event.timestamp
        switch event.phase {
        case .began:
            swipe = IslandSwipe()
            armed = nil
            pull(event)
        case .changed:
            pull(event)
        case .ended:
            let outcome = swipe.outcome(at: time)
            let wasPulling = controller.pull.distance != 0
            withAnimation(IslandAnimation.release) { controller.pull.distance = 0 }
            if wasPulling || outcome != nil { controller.endPull(outcome) }
        case .cancelled:
            withAnimation(IslandAnimation.release) { controller.pull.distance = 0 }
            controller.endPull(nil)
        default:
            break
        }
    }

    private func pull(_ event: NSEvent) {
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        swipe.add(x: event.scrollingDeltaX, y: event.scrollingDeltaY * sign, at: event.timestamp)
        guard swipe.isVertical else {
            if controller.pull.distance != 0 { controller.pull.distance = 0 }
            return
        }
        if controller.pull.distance == 0 { controller.beginPull() }
        controller.pull.distance = swipe.travel
        // A tick tells that letting go now is enough.
        let reached: IslandSwipe.Outcome? = abs(swipe.travel) < IslandSwipe.threshold ? nil : swipe.travel > 0 ? .down : .up
        if reached != armed {
            armed = reached
            if reached != nil { Feedback.play(.tick) }
        }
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
        guard !controller.isConcealed, let panel, let screen, let geometry, !(controller.isDraggingFiles && controller.isExpanded) else { return }
        let pasteboard = NSPasteboard(name: .drag)
        guard pasteboard.changeCount != dragChangeCount,
              pasteboard.types?.contains(.fileURL) == true else { return }
        let zone = IslandLayout
            .frame(for: .compact, in: geometry, slotWidth: IslandLayout.compactSlotWidth, screen: screen.frame)
            .insetBy(dx: -60, dy: -40)
        guard zone.contains(NSEvent.mouseLocation) else { return }
        controller.beginFileDrag()
        catchFiles()
    }

    private func catchFiles() {
        guard catcher == nil, controller.isDraggingFiles, let panel, let screen, let geometry else { return }
        let view = FileCatcherView()
        view.hovering = { [weak self] point in self?.hoverFiles(at: point) ?? false }
        view.dropped = { [weak self] urls in self?.drop(urls) ?? false }
        view.ended = { [weak self] in self?.controller.endFileDrag() }
        let frame = IslandLayout.frame(for: .expanded, in: geometry, slotWidth: controller.slotWidth, screen: screen.frame)
        let catcher = FileCatcher(frame: frame, view: view)
        self.catcher = catcher
        // Where there is no `NotchSpace`, both are in the same one.
        panel.ignoresMouseEvents = true
        catcher.orderFrontRegardless()
        removeCatcher()
    }

    /// Once the drag is over, or the island has closed.
    private func removeCatcher() {
        guard !controller.isDraggingFiles else {
            withObservationTracking { _ = controller.isDraggingFiles } onChange: { [weak self] in
                Task { @MainActor in self?.removeCatcher() }
            }
            return
        }
        catcher?.orderOut(nil)
        catcher = nil
        dropZone.hover(at: nil)
    }

    private func hoverFiles(at point: CGPoint?) -> Bool {
        guard let panel else { return false }
        dropZone.hover(at: point.map {
            let inside = panel.convertPoint(fromScreen: $0)
            return CGPoint(x: inside.x, y: panel.frame.height - inside.y)
        })
        return dropZone.hovered != nil
    }

    private func drop(_ urls: [URL]) -> Bool {
        guard let target = host.dropTargets.first(where: { $0.id == dropZone.hovered }) else { return false }
        target.perform(urls)
        controller.endFileDrag(dropped: true)
        return true
    }

    private func pointerMoved() {
        guard !controller.isConcealed, let panel, let screen, let geometry else { return }
        // Called for every move of the mouse: once it has left the surroundings of the island, there is nothing to work out.
        let isNear = panel.frame.insetBy(dx: -20, dy: -20).contains(NSEvent.mouseLocation)
        defer { isPointerNear = isNear }
        guard isNear || isPointerNear else { return }
        let slotWidth = controller.slotWidth
        let banner = controller.current?.activity.banner?.size
        let isBare = controller.current == nil && (controller.mode == .idle || controller.mode == .peek)
        let mode = (geometry.isFloating || !controller.hidden.isEmpty) && isBare ? .compact : controller.mode
        let peek = controller.peekShape
        let island = IslandLayout.frame(for: mode, in: geometry, slotWidth: slotWidth, peek: peek, banner: banner, screen: screen.frame)
        let inside = island.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation)
        let onBubble = !inside && (controller.mode == .compact || controller.mode == .peek) && controller.secondary.map { secondary in
            IslandLayout.bubbleFrame(
                in: geometry, slotWidth: slotWidth,
                isOpen: controller.isHoveringBubble && secondary.activity.stop != nil, banner: banner, screen: screen.frame
            )
            .offsetBy(dx: CompanionView.room(for: controller.companion, mode: controller.mode, on: .right), dy: 0)
            .insetBy(dx: -4, dy: -4).contains(NSEvent.mouseLocation)
        } ?? false
        panel.ignoresMouseEvents = controller.isDraggingFiles || !(inside || onBubble)
        let room = CompanionSettings.place.value == CompanionPlace.island.rawValue
            ? CGRect(x: CompanionSettings.side.value == CompanionSide.right.rawValue
                        ? island.maxX - IslandLayout.flare : island.minX - IslandLayout.companionWidth + IslandLayout.flare,
                     y: island.maxY - geometry.barHeight,
                     width: IslandLayout.companionWidth, height: geometry.barHeight)
            : nil
        controller.companion.pointerMoved(to: NSEvent.mouseLocation, bottom: island.minY, room: room, isOpen: controller.isExpanded)
        controller.setHoveringBubble(onBubble)
        controller.setHovering(inside)
    }
}
