import AppKit
import NesosKit
import os
import SwiftUI

@MainActor
final class LockScreenPanel {
    static let size = CGSize(width: 460, height: 200)

    private let controller: IslandController
    private let space: NotchSpace?
    private var panel: IslandPanel?
    private var observers: [any NSObjectProtocol] = []
    private static let logger = Logger(subsystem: "app.nesos", category: "lockScreen")

    init(controller: IslandController, space: NotchSpace?) {
        self.controller = controller
        self.space = space
    }

    func start() {
        let center = DistributedNotificationCenter.default()
        observers = [
            center.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.locked() }
            },
            center.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.unlocked() }
            },
        ]
    }

    func stop() {
        observers.forEach(DistributedNotificationCenter.default().removeObserver)
        observers.removeAll()
        hide()
    }

    private func locked() {
        controller.blocksExpansion = !IslandSettings.opensOnLockScreen.value
        show()
    }

    private func unlocked() {
        controller.blocksExpansion = false
        hide()
    }

    private func show() {
        guard IslandSettings.showsOnLockScreen.value, let activity = controller.current?.activity,
              activity.showsOnLockScreen, activity.expanded != nil, let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let size = Self.size
        let frame = NSRect(
            x: screen.frame.midX - size.width / 2,
            y: screen.frame.minY + screen.frame.height * 0.42,
            width: size.width,
            height: size.height
        )
        let panel = self.panel ?? IslandPanel(contentRect: frame)
        panel.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        panel.canBecomeVisibleWithoutLogin = true
        panel.ignoresMouseEvents = false
        panel.setFrame(frame, display: true)
        panel.contentView = IslandHostingView(rootView: LockScreenCard(controller: controller))
        panel.orderFrontRegardless()
        if self.panel == nil { space?.adopt(panel) }
        self.panel = panel
        Self.logger.notice("Lock screen card shown, space \(self.space == nil ? "missing" : "ready", privacy: .public), activity \(self.controller.current?.id.feature.rawValue ?? "none", privacy: .public)")
    }

    private func hide() {
        panel?.orderOut(nil)
    }
}

private struct LockScreenCard: View {
    let controller: IslandController

    var body: some View {
        let shape = IslandShape(topRadius: 0, bottomRadius: 30, isFloating: true)
        Group {
            if let entry = controller.current, entry.activity.showsOnLockScreen, let expanded = entry.activity.expanded {
                expanded
                    .id(entry.id)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 18)
                    .frame(width: LockScreenPanel.size.width, height: LockScreenPanel.size.height)
                    .foregroundStyle(.white)
                    .background(shape.fill(.black.opacity(0.78)))
                    .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 1))
                    .clipShape(shape)
                    .shadow(color: .black.opacity(0.4), radius: 20, y: 8)
                    .transition(.blurReplace.combined(with: .scale(0.96)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .animation(IslandAnimation.content, value: controller.current?.id)
    }
}
