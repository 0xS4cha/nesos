import AppKit
import NesosKit
import os
import SwiftUI

@MainActor
final class LockScreenPanel {
    /// Room for the card, two columns of glyphs and their shadows.
    static let size = CGSize(width: 580, height: 170)

    private let controller: IslandController
    private let host: FeatureHost
    private let space: NotchSpace?
    private var panel: IslandPanel?
    private var observers: [any NSObjectProtocol] = []
    private static let logger = Logger(subsystem: "app.nesos", category: "lockScreen")

    init(controller: IslandController, host: FeatureHost, space: NotchSpace?) {
        self.controller = controller
        self.host = host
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
        // To look at it without locking the Mac.
        if ProcessInfo.processInfo.environment["NESOS_LOCKED"] != nil { locked() }
    }

    func stop() {
        observers.forEach(DistributedNotificationCenter.default().removeObserver)
        observers.removeAll()
        hide()
    }

    private func locked() {
        controller.isLocked = true
        controller.blocksExpansion = !IslandSettings.opensOnLockScreen.value
        show()
    }

    private func unlocked() {
        controller.isLocked = false
        controller.blocksExpansion = false
        hide()
    }

    private func show() {
        guard host.isEnabled("lockScreen"), IslandSettings.showsOnLockScreen.value, let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let size = Self.size
        // Above the name and the password field, wherever macOS puts them on this screen.
        let frame = NSRect(
            x: screen.frame.midX - size.width / 2,
            y: screen.frame.minY + max(screen.frame.height * 0.24, 210),
            width: size.width,
            height: size.height
        )
        let panel = self.panel ?? IslandPanel(contentRect: frame)
        panel.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        panel.canBecomeVisibleWithoutLogin = true
        panel.ignoresMouseEvents = false
        panel.setFrame(frame, display: true)
        panel.contentView = FirstClickHostingView(rootView: LockScreenView(host: host))
        panel.orderFrontRegardless()
        if self.panel == nil { space?.adopt(panel) }
        self.panel = panel
        Self.logger.notice("Lock screen shown, space \(self.space == nil ? "missing" : "ready", privacy: .public), \(self.host.lockItems.count) items")
    }

    private func hide() {
        panel?.orderOut(nil)
    }
}

/// One card, and the others as glyphs beside it. A click on a glyph gives it the card.
struct LockScreenView: View {
    let host: FeatureHost

    @AppStorage(IslandSettings.hiddenOnLockScreen.key) private var hidden = IslandSettings.hiddenOnLockScreen.defaultValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var chosen: FeatureID?

    private static let gap: CGFloat = 8

    var body: some View {
        let off = Set(hidden.split(separator: ",").map { FeatureID(String($0)) })
        let items = host.lockItems.filter { !off.contains($0.id) }
        let front = items.first { $0.id == chosen } ?? items.first
        let others = items.filter { $0.id != front?.id }
        HStack(spacing: Self.gap) {
            if let front {
                front.card
                    .padding(.horizontal, 18)
                    .frame(width: LockItem.cardSize.width, height: LockItem.cardSize.height)
                    .lockGlass(cornerRadius: 28)
                    .id(front.id)
                    .transition(reduceMotion ? .opacity : AnyTransition(.blurReplace.combined(with: .scale(0.95))))
            }
            if !others.isEmpty { column(Array(others.prefix(2))) }
            if others.count > 2 { column(Array(others.dropFirst(2).prefix(2))) }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .animation(IslandAnimation.content, value: items.map(\.id))
        .animation(IslandAnimation.content, value: front?.id)
    }

    private func column(_ items: [LockItem]) -> some View {
        VStack(spacing: Self.gap) {
            ForEach(items) { glyph($0) }
        }
    }

    private func glyph(_ item: LockItem) -> some View {
        Button {
            Feedback.play(.tick)
            chosen = item.id
        } label: {
            item.glyph
                .frame(width: LockItem.glyphSize, height: LockItem.glyphSize)
                .lockGlass(cornerRadius: LockItem.glyphSize / 2)
                .contentShape(.circle)
        }
        .buttonStyle(PressStyle())
        .help(Text(verbatim: item.title))
        .accessibilityLabel(Text(verbatim: item.title))
        .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
    }
}

private extension View {
    /// Dark enough for white text on a bright wallpaper.
    @ViewBuilder
    func lockGlass(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(.black.opacity(0.4)), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape).overlay(shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
        }
    }
}
