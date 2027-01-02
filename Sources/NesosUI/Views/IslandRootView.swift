import NesosKit
import SwiftUI

public struct IslandRootView: View {
    let controller: IslandController
    let host: FeatureHost
    let geometry: NotchGeometry

    @AppStorage(IslandSettings.showsAccentOutline.key)
    private var showsAccentOutline = IslandSettings.showsAccentOutline.defaultValue
    @AppStorage(IslandSettings.look.key) private var look = IslandSettings.look.defaultValue
    @AppStorage(IslandSettings.widgetStyle.key) private var widgetStyle = IslandSettings.widgetStyle.defaultValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var contentHeight: CGFloat?
    @State private var isEditingHome = false
    @State private var lastEffect = 0
    @State private var stage = HeroStage()
    @State private var effects = IslandEffects()
    @State private var flight: Flight?
    @State private var systemWidgetStyle = SystemWidgetStyleMonitor()

    private var appearance: IslandAppearance {
        let forced = WidgetStyle(rawValue: widgetStyle) ?? .followSystem
        return IslandAppearance(
            look: IslandLook(rawValue: look) ?? .minimal,
            widgetStyle: forced == .followSystem ? systemWidgetStyle.style : forced
        )
    }

    public init(controller: IslandController, host: FeatureHost, geometry: NotchGeometry) {
        self.controller = controller
        self.host = host
        self.geometry = geometry
    }

    public var body: some View {
        let mode = controller.mode
        let current = controller.current
        let slotWidth = controller.slotWidth
        let peek = controller.peekShape
        let size = IslandLayout.size(for: mode, in: geometry, slotWidth: slotWidth, contentHeight: contentHeight, peek: peek, banner: current?.activity.banner?.size)
        let appearance = appearance
        let accent = mode == .idle || !showsAccentOutline || !appearance.showsOutline ? nil : current?.activity.accent

        content(for: mode, current: current)
            .environment(\.heroStage, stage)
            .environment(\.featureHost, host)
            .colouring(appearance.colouring)
            .fontDesign(appearance.fontDesign)
            .modifier(IslandBody(
                pull: controller.pull, mode: mode, size: size, geometry: geometry,
                isGlass: appearance.usesGlass && mode == .expanded, hasBanner: current?.activity.banner != nil, accent: accent, effects: effects
            ))
            .onTapGesture {
                if mode != .expanded { controller.toggleExpanded() }
            }
            .background(alignment: .topTrailing) { bubble(mode: mode) }
            .background(alignment: .top) {
                CompanionView(companion: controller.companion, size: size, mode: mode, geometry: geometry)
            }
            .modifier(CompanionRecoil(companion: controller.companion))
            .shadow(color: .black.opacity(mode == .expanded ? 0.45 : 0), radius: 14, y: 6)
            .padding(.top, geometry.topInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .overlay(alignment: .topLeading) {
                if let flight {
                    HeroFlight(flight: flight, stage: stage) { landed(flight.id) }
                        .colouring(appearance.colouring)
                        .fontDesign(appearance.fontDesign)
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(.named(HeroStage.space))
            .environment(\.colorScheme, .dark)
            .animation(IslandAnimation.resize(to: mode, reduced: reduceMotion), value: mode)
            .animation(IslandAnimation.content, value: current?.id)
            .animation(IslandAnimation.content, value: slotWidth)
            .animation(IslandAnimation.content, value: peek)
            .animation(IslandAnimation.content, value: contentHeight)
            .animation(IslandAnimation.content, value: current?.activity.banner?.size)
            .animation(IslandAnimation.content, value: accent)
            .animation(IslandAnimation.content, value: controller.isDraggingFiles)
            .animation(IslandAnimation.content, value: appearance)
            .onChange(of: mode) { old, new in
                if new == .expanded {
                    Feedback.play(.open)
                } else if old == .expanded {
                    Feedback.play(.close)
                }
                if new != .expanded { isEditingHome = false }
                if (old == .expanded) != (new == .expanded) { takeOff(opening: new == .expanded) }
            }
            .onChange(of: isEditingHome) { _, isEditing in controller.holdsOpen = isEditing }
            .onChange(of: current?.effectRun) { _, run in
                // An older activity coming back to the front has already played its effect.
                guard let current, let run, run > lastEffect, let effect = current.activity.effect else { return }
                lastEffect = run
                guard !reduceMotion else { return }
                effects.play(effect, tint: current.activity.accent ?? .white)
            }
    }

    private func bubble(mode: IslandMode) -> some View {
        ZStack(alignment: .leading) {
            if mode == .compact || mode == .peek, let secondary = controller.secondary {
                SecondaryBubble(
                    activity: secondary.activity,
                    isHovering: controller.isHoveringBubble,
                    open: { controller.expand(on: secondary.id) }
                )
                .id(secondary.id)
                .transition(reduceMotion ? .opacity : .drop(from: geometry.isFloating ? 10 : IslandLayout.flare))
            }
        }
        .frame(width: IslandLayout.bubbleSize + IslandLayout.bubbleStopWidth, height: IslandLayout.bubbleSize, alignment: .leading)
        // A bubble that leaves is not laid out again: without this, it stays where the island ended before shrinking.
        .geometryGroup()
        .offset(
            x: IslandLayout.bubbleSize + IslandLayout.bubbleStopWidth + IslandLayout.bubbleGap
                + CompanionView.room(for: controller.companion, mode: mode, on: .right),
            y: (geometry.barHeight - IslandLayout.bubbleSize) / 2
        )
        .animation(IslandAnimation.content, value: controller.companion.isOut)
        .animation(IslandAnimation.drop, value: controller.secondary?.id)
        .animation(IslandAnimation.drop, value: mode == .expanded)
    }

    /// Sends the heroes of the activity on their way. A journey already under way just turns back.
    private func takeOff(opening: Bool) {
        if let running = flight, running.isOpening != opening {
            flight?.isOpening = opening
            return
        }
        guard !reduceMotion, !controller.isDraggingFiles, let activity = controller.current?.activity, activity.expanded != nil else { return }
        let heroes = activity.heroes.filter { hero in
            guard stage.closed[hero.id] != nil else { return false }
            // Scrolled to another page, its open place is out of the island.
            return opening || stage.open[hero.id].map { $0.midX > 0 && $0.midX < canvasWidth && isOnFirstPage($0) } ?? false
        }
        guard !heroes.isEmpty else { return }
        stage.travelling = Set(heroes.map(\.id))
        flight = Flight(heroes: heroes, startsOpen: !opening, isOpening: opening)
    }

    private var canvasWidth: CGFloat { IslandLayout.canvasSize(in: geometry).width }

    private func isOnFirstPage(_ rect: CGRect) -> Bool {
        let width = IslandLayout.size(for: .expanded, in: geometry).width
        return abs(rect.midX - canvasWidth / 2) < width / 2
    }

    private func landed(_ id: UUID) {
        guard flight?.id == id else { return }
        flight = nil
        stage.travelling = []
        if !controller.isExpanded { stage.forgetOpen() }
    }

    @ViewBuilder
    private func content(for mode: IslandMode, current: IslandController.Entry?) -> some View {
        switch mode {
        case .idle:
            Color.clear
        case .compact, .peek:
            if let current {
                VStack(spacing: 0) {
                    CompactView(activity: current.activity, geometry: geometry) { controller.measured(slot: $0, of: current.id) }
                    if let banner = current.activity.banner {
                        banner.view.frame(width: banner.size.width, height: banner.size.height)
                    }
                    if mode == .peek, let peek = current.activity.peek {
                        CappedLayout(widths: IslandLayout.peekLineWidths) {
                            peek
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.ink(.strong))
                                .lineLimit(1)
                        }
                            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { controller.measured(line: $0, of: current.id) }
                            .frame(height: IslandLayout.peekLineHeight - 6, alignment: .center)
                            .padding(.bottom, 6)
                            .transition(.blurReplace.combined(with: .offset(y: -8)))
                    }
                }
                .environment(\.heroPlace, .closed)
                .id(current.id)
                .transition(.blurReplace.combined(with: .scale(0.92)))
            }
        case .expanded:
            ExpandedView(
                controller: controller,
                host: host,
                geometry: geometry,
                isDraggingFiles: controller.isDraggingFiles,
                contentHeight: $contentHeight,
                isEditingHome: $isEditingHome
            )
                .environment(\.heroPlace, .open)
                .transition(.blurReplace.combined(with: .scale(0.96, anchor: .top)))
        }
    }
}

private struct CompactView: View {
    let activity: IslandActivity
    let geometry: NotchGeometry
    let measured: (CGFloat) -> Void

    var body: some View {
        SlotLayout(gap: geometry.centerGap, maximum: activity.compactWidth ?? IslandLayout.slotWidths.upperBound) {
            // Each in a stack: an activity can give nothing, or several views.
            HStack(spacing: 0) { activity.leading }
            HStack(spacing: 0) { activity.trailing }
        }
        .onGeometryChange(for: CGFloat.self) { [gap = geometry.centerGap] in ($0.size.width - gap) / 2 } action: { measured($0) }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, IslandLayout.compactInset(geometry))
        .frame(height: geometry.barHeight)
        .font(.system(size: 13, weight: .semibold))
        .monospacedDigit()
        .lineLimit(1)
        .foregroundStyle(.white)
    }
}
