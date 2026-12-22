import SwiftUI

/// Something drawn both in the closed and in the open island, such as an artwork.
/// It travels from one place to the other instead of fading.
public struct IslandHero: Identifiable {
    /// Where the journey is: 0 in the closed island, 1 in the open one.
    public struct Phase {
        public let progress: Double

        public init(progress: Double) { self.progress = progress }

        public func mix(_ closed: CGFloat, _ open: CGFloat) -> CGFloat { closed + (open - closed) * progress }
    }

    public let id: String
    public let content: (Phase) -> AnyView
}

/// Knows where each hero stands in the closed and in the open island.
@MainActor
@Observable
public final class HeroStage {
    public enum Place { case closed, open }

    public private(set) var closed: [String: CGRect] = [:]
    public private(set) var open: [String: CGRect] = [:]
    /// Heroes on their way, drawn above the island: their usual copies hide meanwhile.
    public var travelling: Set<String> = []

    nonisolated public static let space = "island"

    public init() {}

    func report(_ id: String, at rect: CGRect, in place: Place) {
        switch place {
        case .closed: if closed[id] != rect { closed[id] = rect }
        case .open: if open[id] != rect { open[id] = rect }
        }
    }

    public func forgetOpen() {
        if !open.isEmpty { open = [:] }
    }
}

public extension EnvironmentValues {
    @Entry var heroStage: HeroStage?
    @Entry var heroPlace: HeroStage.Place?
}

public extension View {
    /// Marks where a hero of the activity stands. Use the same name in the closed and in the open view.
    func islandHero(_ id: String) -> some View { modifier(HeroMark(id: id)) }
}

private struct HeroMark: ViewModifier {
    let id: String
    @Environment(\.heroStage) private var stage
    @Environment(\.heroPlace) private var place

    func body(content: Content) -> some View {
        if let stage, let place {
            content
                .opacity(stage.travelling.contains(id) ? 0 : 1)
                .transaction { $0.animation = stage.travelling.contains(id) ? nil : $0.animation }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(HeroStage.space)) } action: {
                    stage.report(id, at: $0, in: place)
                }
        } else {
            content
        }
    }
}
