import NesosKit
import SwiftUI

struct ExpandedView: View {
    let current: IslandController.Entry?
    let host: FeatureHost
    let geometry: NotchGeometry
    var isDraggingFiles = false
    var finishDrop: () -> Void = {}
    var contentHeight: Binding<CGFloat?> = .constant(nil)
    var pageMoves = IslandController.PageMoves()

    @State private var selection: FeatureID?
    @AppStorage(IslandSettings.pageOrder.key) private var pageOrder = IslandSettings.pageOrder.defaultValue
    @AppStorage(IslandSettings.hiddenPages.key) private var hiddenPages = IslandSettings.hiddenPages.defaultValue
    @AppStorage(IslandSettings.headerClock.key) private var headerClock = IslandSettings.headerClock.defaultValue

    struct Page: Identifiable {
        let id: FeatureID
        let systemImage: String
        let view: AnyView
    }

    private var pages: [Page] {
        var pages: [Page] = []
        if let current, let expanded = current.activity.expanded {
            let feature = current.id.feature
            pages.append(Page(id: feature, systemImage: host.descriptor(for: feature)?.systemImage ?? "circle", view: expanded))
        }
        let home = host.homePages
        for id in PageArrangement(order: pageOrder, hidden: hiddenPages).visible(home.map(\.id)) where !pages.contains(where: { $0.id == id }) {
            guard let page = home.first(where: { $0.id == id }) else { continue }
            pages.append(Page(id: page.id, systemImage: page.systemImage, view: page.view))
        }
        return pages
    }

    private func fittingHeight(_ selected: FeatureID?) -> CGFloat? {
        guard let current, !isDraggingFiles, selected == current.id.feature else { return nil }
        return current.activity.expandedHeight
    }

    var body: some View {
        let pages = pages
        let selected = pages.first { $0.id == selection }?.id ?? pages.first?.id

        VStack(spacing: 0) {
            HeaderClockView(style: HeaderClock(rawValue: headerClock) ?? .date)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 26)
                .frame(height: geometry.headerHeight)
            Group {
                if isDraggingFiles {
                    DropZoneView(targets: host.dropTargets, finished: finishDrop)
                        .padding(.horizontal, 26)
                        .transition(.blurReplace)
                } else if pages.isEmpty {
                    Text(Date.now, style: .time)
                        .font(.system(size: 44, weight: .semibold, design: .rounded))
                } else {
                    PagedView(pages: pages, selection: $selection)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            PageDots(pages: pages.map(\.id), selected: selected) { id in
                withAnimation(IslandAnimation.content) { selection = id }
            }
            .opacity(pages.count > 1 && !isDraggingFiles ? 1 : 0)
            .frame(height: 16)
            .padding(.bottom, 4)
        }
        .foregroundStyle(.white)
        .onChange(of: fittingHeight(selected), initial: true) { _, height in contentHeight.wrappedValue = height }
        .onAppear {
            let page = ProcessInfo.processInfo.environment["NESOS_PAGE"].map { FeatureID($0) }
            selection = pages.first { $0.id == page }?.id ?? pages.first?.id
        }
        .onChange(of: selection) { old, _ in
            if old != nil { Feedback.play(.tick) }
        }
        .onChange(of: pageMoves) { _, moves in
            let ids = self.pages.map(\.id)
            guard let index = ids.firstIndex(where: { $0 == selection }) ?? ids.indices.first else { return }
            withAnimation(IslandAnimation.content) { selection = ids[min(max(index + moves.last, 0), ids.count - 1)] }
        }
        .onChange(of: current?.id) { selection = self.pages.first?.id }
    }
}

private struct PagedView: View {
    let pages: [ExpandedView.Page]
    @Binding var selection: FeatureID?

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(pages) { page in
                    page.view
                        .padding(.horizontal, 26)
                        .containerRelativeFrame(.horizontal)
                        .id(page.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $selection)
        .scrollIndicators(.never)
    }
}

private struct PageDots: View {
    let pages: [FeatureID]
    let selected: FeatureID?
    let select: (FeatureID) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(pages, id: \.self) { id in
                Capsule()
                    .fill(.white.opacity(id == selected ? 0.9 : 0.25))
                    .frame(width: id == selected ? 14 : 6, height: 6)
                    .contentShape(Rectangle().inset(by: -4))
                    .onTapGesture { select(id) }
            }
        }
        .animation(IslandAnimation.content, value: selected)
    }
}

private struct HeaderClockView: View {
    let style: HeaderClock

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            switch style {
            case .hidden:
                EmptyView()
            case .date:
                Text(timeline.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
            case .time:
                Text(timeline.date, format: .dateTime.hour().minute())
            case .dateAndTime:
                Text(timeline.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                    + Text("  ·  ")
                    + Text(timeline.date, format: .dateTime.hour().minute())
            }
        }
    }
}
