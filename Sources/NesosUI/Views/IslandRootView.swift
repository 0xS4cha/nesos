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
        let size = IslandLayout.size(for: mode, in: geometry, slotWidth: slotWidth)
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
                        systemImage: host.descriptor(for: secondary.id.feature)?.systemImage ?? "circle.fill",
                        accent: secondary.activity.accent
                    )
                        .id(secondary.id)
                        .offset(x: IslandLayout.bubbleSize + IslandLayout.bubbleGap)
                        .transition(.scale(0.3).combined(with: .opacity))
                }
            }
            .shadow(color: .black.opacity(mode == .expanded ? 0.45 : 0), radius: 14, y: 6)
            .padding(.top, geometry.topInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.colorScheme, .dark)
            .animation(IslandAnimation.resize(to: mode), value: mode)
            .animation(IslandAnimation.content, value: current?.id)
            .animation(IslandAnimation.content, value: slotWidth)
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
                finishDrop: controller.endFileDrag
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
    let systemImage: String
    let accent: Color?

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(accent ?? .white)
            .frame(width: IslandLayout.bubbleSize, height: IslandLayout.bubbleSize)
            .background(Circle().fill(.black))
            .overlay(Circle().strokeBorder((accent ?? .clear).opacity(0.6), lineWidth: 1))
            .allowsHitTesting(false)
    }
}
