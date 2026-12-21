import AppKit
import CoreGraphics
import NesosKit
import SwiftUI

@MainActor
@Observable
final class CleaningSession {
    static let duration = Setting.feature("toolbox", "cleaningSeconds", default: 60)
    static let holdToStop = 2.0

    private(set) var isRunning = false
    private(set) var end = Date.now
    private(set) var holdStart: Date?

    @ObservationIgnored private var tap: CFMachPort?
    @ObservationIgnored private var source: CFRunLoopSource?
    @ObservationIgnored private var box: Unmanaged<TapBox>?
    @ObservationIgnored private var windows: [NSWindow] = []
    @ObservationIgnored private var timer: Task<Void, Never>?

    var canStart: Bool { AXIsProcessTrusted() }

    func start() {
        guard !isRunning else { return }
        guard canStart else {
            Permission.requestAccessibility()
            return
        }
        let box = Unmanaged.passRetained(TapBox(session: self))
        let keys: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
                                   .otherMouseDown, .otherMouseUp, .scrollWheel, .leftMouseDragged, .rightMouseDragged]
        var mask = keys.reduce(CGEventMask(0)) { $0 | CGEventMask(1) << $1.rawValue }
        mask |= CGEventMask(1) << 14
        mask |= CGEventMask(1) << 29
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                return Unmanaged<TapBox>.fromOpaque(userInfo).takeUnretainedValue().handle(type: type, event: event)
            },
            userInfo: box.toOpaque()
        ) else {
            box.release()
            return
        }
        box.takeUnretainedValue().tap = tap
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        self.box = box

        isRunning = true
        end = .now.addingTimeInterval(Double(Self.duration.value))
        holdStart = nil
        showOverlay()
        NSCursor.hide()
        timer = Task { [weak self] in
            while let self, self.isRunning, !Task.isCancelled {
                if Date.now >= self.end { self.stop(); return }
                if let start = self.holdStart, Date.now.timeIntervalSince(start) >= Self.holdToStop { self.stop(); return }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        timer?.cancel()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        box?.release()
        tap = nil
        source = nil
        box = nil
        windows.forEach { $0.orderOut(nil) }
        windows = []
        NSCursor.unhide()
        Feedback.play(.close)
    }

    fileprivate func escape(down: Bool) {
        if down {
            if holdStart == nil { holdStart = .now }
        } else {
            holdStart = nil
        }
    }

    private func showOverlay() {
        windows = NSScreen.screens.map { screen in
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            window.backgroundColor = .black
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            window.contentView = NSHostingView(rootView: CleaningOverlay(session: self))
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            return window
        }
    }

    private nonisolated final class TapBox: @unchecked Sendable {
        weak var session: CleaningSession?
        var tap: CFMachPort?

        init(session: CleaningSession) { self.session = session }

        func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
                return nil
            }
            if type == .keyDown || type == .keyUp, event.getIntegerValueField(.keyboardEventKeycode) == 53 {
                let down = type == .keyDown
                MainActor.assumeIsolated { session?.escape(down: down) }
            }
            return nil
        }
    }
}

private struct CleaningOverlay: View {
    let session: CleaningSession

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let hold = session.holdStart.map { min(context.date.timeIntervalSince($0) / CleaningSession.holdToStop, 1) } ?? 0
            VStack(spacing: 22) {
                Image(systemName: "sparkles")
                    .font(.system(size: 54, weight: .light))
                    .foregroundStyle(.white.opacity(0.85))
                Text("Cleaning mode")
                    .font(.system(size: 28, weight: .semibold))
                Text("The keyboard and the trackpad do nothing for now.")
                    .foregroundStyle(.white.opacity(0.6))
                Text(timerInterval: context.date...max(session.end, context.date), countsDown: true)
                    .font(.system(size: 44, weight: .light).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.85))
                ZStack {
                    Capsule().fill(.white.opacity(0.12))
                    Capsule().fill(.white.opacity(0.8))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .scaleEffect(x: hold, anchor: .leading)
                }
                .frame(width: 220, height: 4)
                Text("Hold Esc to stop")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.5))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
        }
    }
}
