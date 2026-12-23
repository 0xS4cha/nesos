import NesosKit
import SwiftUI

struct ExpandedView: View {
    let controller: IslandController
    let host: FeatureHost
    let geometry: NotchGeometry
    var isDraggingFiles = false
    var finishDrop: () -> Void = {}
    var contentHeight: Binding<CGFloat?> = .constant(nil)
    var isEditingHome: Binding<Bool> = .constant(false)

    static let footerHeight: CGFloat = 20

    @State private var selection: FeatureID?
    @State private var automaticSelection: FeatureID?
    @AppStorage(IslandSettings.rememberLastPage.key) private var rememberLastPage = IslandSettings.rememberLastPage.defaultValue
    @AppStorage(IslandSettings.pageOrder.key) private var pageOrder = IslandSettings.pageOrder.defaultValue
    @AppStorage(IslandSettings.hiddenPages.key) private var hiddenPages = IslandSettings.hiddenPages.defaultValue
    @AppStorage(IslandSettings.shownPages.key) private var shownPages = IslandSettings.shownPages.defaultValue
    @AppStorage(IslandSettings.home.key) private var home = IslandSettings.home.defaultValue
    @AppStorage(IslandSettings.headerClock.key) private var headerClock = IslandSettings.headerClock.defaultValue

    struct Page: Identifiable {
        let id: FeatureID
        let systemImage: String
        let view: AnyView
        var height: CGFloat?
    }

    private var pages: [Page] {
        let current = controller.current
        var pages: [Page] = []
        if let current, let expanded = current.activity.expanded {
            let feature = current.id.feature
            pages.append(Page(id: feature, systemImage: host.descriptor(for: feature)?.systemImage ?? "circle", view: expanded, height: current.activity.expandedHeight))
        }
        let home = host.pages(isEditing: isEditingHome, height: geometry.expandedContentSize.height)
        for id in PageArrangement(order: pageOrder, hidden: hiddenPages, shown: shownPages).visible(home.map(\.id)) where !pages.contains(where: { $0.id == id }) {
            guard let page = home.first(where: { $0.id == id }), !page.isIdle else { continue }
            pages.append(Page(id: page.id, systemImage: page.systemImage, view: page.view, height: page.height))
        }
        if let first = current?.activity.page {
            if let index = pages.firstIndex(where: { $0.id == first }) {
                pages.insert(pages.remove(at: index), at: 0)
            } else if let page = home.first(where: { $0.id == first }) {
                pages.insert(Page(id: page.id, systemImage: page.systemImage, view: page.view, height: page.height), at: 0)
            }
        }
        return pages
    }

    private func openPage(in pages: [Page], requested: FeatureID? = nil) {
        automaticSelection = controller.openingPage(in: pages.map(\.id), rememberLastPage: rememberLastPage, requested: requested)
        selection = automaticSelection
    }

    private func fittingHeight(_ selected: FeatureID?, in pages: [Page]) -> CGFloat? {
        guard !isDraggingFiles else { return nil }
        if selected == PageArrangement.home {
            guard !isEditingHome.wrappedValue else { return nil }
            return HomeBoardView.fittingHeight(
                rows: HomeBoard(home).rowCount(available: host.availableTiles), in: geometry.expandedContentSize.height
            )
        }
        return pages.first { $0.id == selected }?.height
    }

    var body: some View {
        let pages = pages
        let selected = pages.first { $0.id == selection }?.id ?? pages.first?.id

        let isEditing = isEditingHome.wrappedValue

        VStack(spacing: 0) {
            HeaderClockView(style: HeaderClock(rawValue: headerClock) ?? .date)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 26)
                .frame(height: geometry.headerHeight)
                .overlay(alignment: .trailing) {
                    if selected == PageArrangement.home, !isDraggingFiles {
                        EditButton(isEditing: isEditingHome).padding(.trailing, 22)
                    }
                }
            Group {
                if isDraggingFiles {
                    DropZoneView(targets: host.dropTargets, finished: finishDrop)
                        .padding(.horizontal, 26)
                        .transition(.blurReplace)
                } else if pages.isEmpty {
                    Text(Date.now, style: .time)
                        .font(.system(size: 44, weight: .semibold, design: .rounded))
                } else {
                    PagedView(
                        pages: pages.map { page in
                            var page = page
                            page.height = fittingHeight(page.id, in: pages)
                            return page
                        },
                        selection: $selection,
                        fullHeight: geometry.expandedContentSize.height,
                        footer: isEditing ? 8 : Self.footerHeight
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            PageDots(pages: pages.map(\.id), selected: selected) { id in
                withAnimation(IslandAnimation.content) { selection = id }
            }
            .opacity(pages.count > 1 && !isDraggingFiles && !isEditing ? 1 : 0)
            .frame(height: isEditing ? 4 : Self.footerHeight - 4)
            .padding(.bottom, 4)
        }
        .foregroundStyle(.white)
        .onChange(of: fittingHeight(selected, in: pages), initial: true) { _, height in contentHeight.wrappedValue = height }
        .onAppear {
            let page = ProcessInfo.processInfo.environment["NESOS_PAGE"].map { FeatureID($0) }
            openPage(in: pages, requested: page)
        }
        .onChange(of: selection) { old, new in
            if rememberLastPage, let new, new != automaticSelection, new != controller.priorityPage, !isDraggingFiles {
                controller.lastPage = new
            }
            automaticSelection = nil
            if new != PageArrangement.home { isEditingHome.wrappedValue = false }
            if old != nil { Feedback.play(.tick) }
        }
        .onChange(of: controller.pageMoves) { _, moves in
            let ids = self.pages.map(\.id)
            guard let index = ids.firstIndex(where: { $0 == selection }) ?? ids.indices.first else { return }
            withAnimation(IslandAnimation.content) { selection = ids[min(max(index + moves.last, 0), ids.count - 1)] }
        }
        .onChange(of: rememberLastPage ? nil : controller.current?.id) {
            if !rememberLastPage, !isEditingHome.wrappedValue { selection = self.pages.first?.id }
        }
        .onChange(of: rememberLastPage ? controller.activityPage : nil) {
            if rememberLastPage, !isEditingHome.wrappedValue {
                openPage(in: self.pages)
            }
        }
    }
}

private struct EditButton: View {
    @Binding var isEditing: Bool

    var body: some View {
        Button {
            Feedback.play(.tick)
            withAnimation(IslandAnimation.content) { isEditing.toggle() }
        } label: {
            Group {
                if isEditing {
                    Text("Done").foregroundStyle(.black).padding(.horizontal, 10).frame(height: 20).background(.white, in: .capsule)
                } else {
                    Image(systemName: "pencil").foregroundStyle(.white.opacity(0.5)).frame(width: 24, height: 24)
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .help("Choose and arrange the blocks")
    }
}

private struct PagedView: View {
    let pages: [ExpandedView.Page]
    @Binding var selection: FeatureID?
    /// The most a page can take. The scroll view keeps this height whatever the island does: resized while it moves
    /// to a page, it would stop on the next one.
    let fullHeight: CGFloat
    /// What the island keeps under the pages.
    let footer: CGFloat

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(pages) { page in
                    page.view
                        .padding(.horizontal, 26)
                        .containerRelativeFrame(.horizontal)
                        .frame(height: max(min(page.height ?? fullHeight, fullHeight) - footer, 0))
                        .animation(IslandAnimation.content, value: page.height)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .id(page.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $selection)
        .scrollIndicators(.never)
        // Heroes start above the page.
        .scrollClipDisabled()
        .frame(height: max(fullHeight - footer, 0))
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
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
