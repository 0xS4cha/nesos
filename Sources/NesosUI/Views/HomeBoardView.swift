import NesosKit
import SwiftUI

extension FeatureHost {
    static let homeID: FeatureID = "home"

    /// The blocks to choose from. The clock needs no feature.
    var tiles: [HomeTile] {
        [HomeTile(id: HomeTile.clockID, title: String(localized: "Clock"), systemImage: "clock") { ClockTile(size: $0) }] + homeTiles
    }

    /// Every page but the live activity.
    func pages(isEditing: Binding<Bool> = .constant(false)) -> [HomePage] {
        [HomePage(
            id: Self.homeID, title: String(localized: "At a Glance"), systemImage: "square.grid.2x2.fill",
            view: AnyView(HomeBoardView(host: self, isEditing: isEditing))
        )] + homePages
    }
}

extension PageArrangement {
    /// The home page comes first until it is moved.
    init(pages order: String, hidden: String) {
        self.init(order: order, hidden: hidden)
        if !self.order.contains(FeatureHost.homeID) { self.order.insert(FeatureHost.homeID, at: 0) }
    }
}

struct HomeBoardView: View {
    let host: FeatureHost
    @Binding var isEditing: Bool

    @AppStorage(IslandSettings.home.key) private var home = IslandSettings.home.defaultValue
    @State private var drag: Drag?

    private struct Drag: Equatable {
        let id: String
        let start: CGPoint
        var offset: CGSize
    }

    private static let gap: CGFloat = 8

    private var board: HomeBoard { HomeBoard(home) }

    var body: some View {
        let tiles = Dictionary(host.tiles.map { ($0.id, $0) }) { first, _ in first }
        let available = Set(tiles.keys)
        let places = board.places(available: available)
        VStack(spacing: 6) {
            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    if isEditing { EmptyCells(places: places, cell: cell(in: proxy.size), gap: Self.gap) }
                    ForEach(places) { place in
                        if let tile = tiles[place.id] {
                            card(tile, at: place, among: places, available: available, in: proxy.size)
                        }
                    }
                    if places.isEmpty, !isEditing {
                        Text("Nothing here yet. The pencil adds blocks.")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.5))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .animation(IslandAnimation.content, value: places)
            }
            if isEditing {
                Tray(
                    tiles: host.tiles.filter { tile in !places.contains { $0.id == tile.id } },
                    discover: host.features.first { $0.makeHub(host: host) != nil }.map { hub in
                        { host.openSettings(of: hub.descriptor.id) }
                    },
                    canAdd: { board.adding($0, available: available) != nil }
                ) { id in
                    change(board.adding(id, available: available))
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.vertical, 4)
    }

    private func cell(in size: CGSize) -> CGSize {
        CGSize(
            width: (size.width - Self.gap * CGFloat(HomeBoard.columns - 1)) / CGFloat(HomeBoard.columns),
            height: (size.height - Self.gap * CGFloat(HomeBoard.rows - 1)) / CGFloat(HomeBoard.rows)
        )
    }

    private func frame(_ place: HomeBoard.Place, in size: CGSize) -> CGRect {
        let cell = cell(in: size)
        return CGRect(
            x: CGFloat(place.column) * (cell.width + Self.gap), y: CGFloat(place.row) * (cell.height + Self.gap),
            width: place.item.size == .wide ? cell.width * 2 + Self.gap : cell.width, height: cell.height
        )
    }

    private func card(
        _ tile: HomeTile, at place: HomeBoard.Place, among places: [HomeBoard.Place], available: Set<String>, in size: CGSize
    ) -> some View {
        let frame = frame(place, in: size)
        let isDragged = drag?.id == place.id
        let origin = isDragged ? drag.map { CGPoint(x: $0.start.x + $0.offset.width, y: $0.start.y + $0.offset.height) } ?? frame.origin : frame.origin
        return tile.view(place.item.size)
            .frame(width: max(frame.width, 0), height: max(frame.height, 0))
            .opacity(isEditing ? 0.6 : 1)
            .allowsHitTesting(!isEditing)
            .background(.white.opacity(isDragged ? 0.16 : 0.07), in: .rect(cornerRadius: 14, style: .continuous))
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            .overlay {
                if isEditing {
                    EditHandles(
                        size: place.item.size,
                        canResize: board.resizing(place.id, available: available) != nil,
                        remove: { change(board.removing(place.id, available: available)) },
                        resize: { change(board.resizing(place.id, available: available)) }
                    )
                }
            }
            .scaleEffect(isDragged ? 1.05 : 1)
            .contentShape(.rect)
            .gesture(isEditing ? dragging(place, from: frame, among: places, available: available, in: size) : nil)
            .offset(x: origin.x, y: origin.y)
            .zIndex(isDragged ? 1 : 0)
            .transition(.scale(0.8).combined(with: .opacity))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: tile.title))
    }

    private func dragging(
        _ place: HomeBoard.Place, from frame: CGRect, among places: [HomeBoard.Place], available: Set<String>, in size: CGSize
    ) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { value in
                if drag?.id != place.id { drag = Drag(id: place.id, start: frame.origin, offset: .zero) }
                drag?.offset = value.translation
                guard let drag else { return }
                let centre = CGPoint(
                    x: drag.start.x + drag.offset.width + frame.width / 2, y: drag.start.y + drag.offset.height + frame.height / 2
                )
                if let target = places.first(where: { $0.id != place.id && self.frame($0, in: size).contains(centre) }) {
                    change(board.moving(place.id, to: target.id, available: available))
                }
            }
            .onEnded { _ in withAnimation(IslandAnimation.content) { drag = nil } }
    }

    private func change(_ board: HomeBoard?) {
        guard let board else { return }
        Feedback.play(.tick)
        withAnimation(IslandAnimation.content) { home = board.text }
    }
}

private struct EmptyCells: View {
    let places: [HomeBoard.Place]
    let cell: CGSize
    let gap: CGFloat

    var body: some View {
        let free = (0..<(HomeBoard.columns * HomeBoard.rows)).filter { index in
            !places.contains { place in
                let first = place.row * HomeBoard.columns + place.column
                return index == first || (place.item.size == .wide && index == first + 1)
            }
        }
        ForEach(free, id: \.self) { index in
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .frame(width: max(cell.width, 0), height: max(cell.height, 0))
                .offset(
                    x: CGFloat(index % HomeBoard.columns) * (cell.width + gap),
                    y: CGFloat(index / HomeBoard.columns) * (cell.height + gap)
                )
        }
    }
}

private struct EditHandles: View {
    let size: HomeTile.Size
    let canResize: Bool
    let remove: () -> Void
    let resize: () -> Void

    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(.white.opacity(0.3), lineWidth: 1)
            .overlay(alignment: .topTrailing) { handle("minus", help: "Remove", action: remove) }
            .overlay(alignment: .bottomTrailing) {
                handle(size == .wide ? "arrow.right.and.line.vertical.and.arrow.left" : "arrow.left.and.right",
                       help: size == .wide ? "Smaller" : "Larger", action: resize)
                    .opacity(canResize ? 1 : 0.3)
                    .disabled(!canResize)
            }
    }

    private func handle(_ symbol: String, help: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 18, height: 18)
                .background(.white, in: .circle)
                .padding(4)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .help(help)
        .accessibilityLabel(Text(help))
    }
}

private struct Tray: View {
    let tiles: [HomeTile]
    let discover: (() -> Void)?
    let canAdd: (String) -> Bool
    let add: (String) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(tiles) { tile in
                    Button { add(tile.id) } label: {
                        Label { Text(verbatim: tile.title) } icon: { Image(systemName: "plus") }
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .frame(height: 22)
                            .background(.white.opacity(0.14), in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(PressStyle())
                    .disabled(!canAdd(tile.id))
                    .opacity(canAdd(tile.id) ? 1 : 0.35)
                    .help(canAdd(tile.id) ? "Add this block" : "No room left: remove or shrink a block")
                }
                if let discover {
                    Button(action: discover) {
                        Label("Discover more…", systemImage: "puzzlepiece.extension.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 10)
                            .frame(height: 22)
                            .overlay(Capsule().strokeBorder(.white.opacity(0.25)))
                            .contentShape(.capsule)
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
        .scrollIndicators(.never)
        .frame(height: 22)
    }
}

private struct ClockTile: View {
    let size: HomeTile.Size

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            TileFace(
                systemImage: "clock", tint: .white,
                title: Text(timeline.date, format: size == .wide
                    ? .dateTime.weekday(.wide).day().month(.wide) : .dateTime.weekday(.abbreviated).day())
            ) {
                Text(timeline.date, format: .dateTime.hour().minute())
                    .font(.system(size: size == .wide ? 28 : 21, weight: .semibold, design: .rounded))
            }
        }
    }
}
