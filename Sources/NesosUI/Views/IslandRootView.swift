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
    @State private var contentHeight: CGFloat?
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
        let slotWidth = current?.activity.compactWidth ?? IslandLayout.compactSlotWidth
        let size = IslandLayout.size(for: mode, in: geometry, slotWidth: slotWidth, contentHeight: contentHeight)
        let shape = IslandShape(
            topRadius: geometry.isFloating ? 0 : IslandLayout.flare,
            bottomRadius: IslandLayout.bottomRadius(for: mode, in: geometry),
            isFloating: geometry.isFloating
        )
        let appearance = appearance
        let glass = appearance.usesGlass && mode == .expanded
        let accent = mode == .idle || !showsAccentOutline || !appearance.showsOutline ? nil : current?.activity.accent

        content(for: mode, current: current, slotWidth: slotWidth)
            .colouring(appearance.colouring)
            .fontDesign(appearance.fontDesign)
            .frame(width: size.width, height: size.height, alignment: .top)
            .background {
                if glass {
                    Color.clear.islandGlass(in: shape)
                        .overlay(alignment: .top) {
                            if !geometry.isFloating {
                                LinearGradient(
                                    stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.45), .init(color: .clear, location: 1)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                .frame(height: geometry.headerHeight + 30)
                            }
                        }
                        .clipShape(shape)
                } else {
                    shape.fill(.black)
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder((accent ?? .clear).opacity(0.6), lineWidth: 1.5)
                    .mask(alignment: .top) {
                        VStack(spacing: 0) {
                            Color.clear.frame(height: geometry.isFloating ? 0 : 2)
                            Color.black
                        }
                    }
            }
            .contentShape(shape)
            .onTapGesture {
                if mode != .expanded { controller.toggleExpanded() }
            }
            .overlay(alignment: .trailing) {
                if mode == .compact, let secondary = controller.secondary {
                    SecondaryBubble(
                        activity: secondary.activity,
                        isHovering: controller.isHoveringBubble,
                        open: { controller.expand(on: secondary.id) }
                    )
                    .id(secondary.id)
                    .transition(.scale(0.3, anchor: .leading).combined(with: .opacity))
                    .frame(width: IslandLayout.bubbleSize + IslandLayout.bubbleStopWidth, alignment: .leading)
                    .offset(x: IslandLayout.bubbleSize + IslandLayout.bubbleStopWidth + IslandLayout.bubbleGap)
                }
            }
            .shadow(color: .black.opacity(mode == .expanded ? 0.45 : 0), radius: 14, y: 6)
            .padding(.top, geometry.topInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.colorScheme, .dark)
            .animation(IslandAnimation.resize(to: mode), value: mode)
            .animation(IslandAnimation.content, value: current?.id)
            .animation(IslandAnimation.content, value: slotWidth)
            .animation(IslandAnimation.content, value: contentHeight)
            .animation(IslandAnimation.content, value: accent)
            .animation(IslandAnimation.content, value: controller.isDraggingFiles)
            .animation(IslandAnimation.content, value: controller.secondary?.id)
            .animation(IslandAnimation.content, value: appearance)
            .onChange(of: mode) { old, new in
                if new == .expanded {
                    Feedback.play(.open)
                } else if old == .expanded {
                    Feedback.play(.close)
                }
            }
    }

    @ViewBuilder
    private func content(for mode: IslandMode, current: IslandController.Entry?, slotWidth: CGFloat) -> some View {
        switch mode {
        case .idle:
            Color.clear
        case .compact:
            if let current {
                CompactView(activity: current.activity, geometry: geometry, slotWidth: slotWidth)
                    .id(current.id)
                    .transition(.blurReplace.combined(with: .scale(0.92)))
            }
        case .expanded:
            ExpandedView(
                current: current,
                host: host,
                geometry: geometry,
                isDraggingFiles: controller.isDraggingFiles,
                finishDrop: controller.endFileDrag,
                contentHeight: $contentHeight,
                pageMoves: controller.pageMoves
            )
                .transition(.blurReplace.combined(with: .scale(0.96, anchor: .top)))
        }
    }
}

private struct CompactView: View {
    let activity: IslandActivity
    let geometry: NotchGeometry
    let slotWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            activity.leading
                .frame(width: slotWidth, alignment: .leading)
            Spacer(minLength: geometry.centerGap)
            activity.trailing
                .frame(width: slotWidth, alignment: .trailing)
        }
        .padding(.horizontal, IslandLayout.compactInset(geometry))
        .frame(height: geometry.barHeight)
        .font(.system(size: 13, weight: .semibold))
        .monospacedDigit()
        .lineLimit(1)
        .foregroundStyle(.white)
    }
}

private struct SecondaryBubble: View {
    let activity: IslandActivity
    let isHovering: Bool
    let open: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: open) {
                (activity.bubble ?? activity.leading)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .frame(width: IslandLayout.bubbleSize, height: IslandLayout.bubbleSize)
                    .scaleEffect(isHovering ? 1.08 : 1)
                    .contentShape(.rect)
            }
            .help("Open")
            if isHovering, let stop = activity.stop {
                Button {
                    Feedback.play(.tick)
                    stop()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .heavy))
                        .frame(width: 20, height: 20)
                        .background(.white.opacity(0.2), in: .circle)
                        .frame(width: IslandLayout.bubbleStopWidth, height: IslandLayout.bubbleSize)
                        .contentShape(.rect)
                }
                .help("Stop")
                .transition(.scale(0.4).combined(with: .opacity))
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .background(.black, in: .capsule)
        .clipShape(.capsule)
        .animation(IslandAnimation.content, value: isHovering)
    }
}
