import NesosKit
import SwiftUI

struct Flight: Identifiable {
    let id = UUID()
    let heroes: [IslandHero]
    let startsOpen: Bool
    var isOpening: Bool
}

/// Draws the heroes between their closed and their open place, on the same spring as the island.
struct HeroFlight: View {
    let flight: Flight
    let stage: HeroStage
    let landed: () -> Void

    @State private var progress: Double

    init(flight: Flight, stage: HeroStage, landed: @escaping () -> Void) {
        self.flight = flight
        self.stage = stage
        self.landed = landed
        _progress = State(initialValue: flight.startsOpen ? 1 : 0)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(flight.heroes) { TravellingHero(hero: $0, stage: stage, progress: progress) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(.white)
        .id(flight.id)
        .onAppear(perform: go)
        .onChange(of: flight.isOpening) { go() }
    }

    private func go() {
        let isOpening = flight.isOpening
        withAnimation(isOpening ? IslandAnimation.open : IslandAnimation.close, completionCriteria: .logicallyComplete) {
            progress = isOpening ? 1 : 0
        } completion: {
            // Turned back on the way, only the last leg lands.
            if progress == (isOpening ? 1 : 0) { landed() }
        }
    }
}

private struct TravellingHero: View, Animatable {
    let hero: IslandHero
    let stage: HeroStage
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        if let closed = stage.closed[hero.id] {
            let open = stage.open[hero.id]
            let rect = Self.mix(closed, open ?? closed, progress)
            hero.content(IslandHero.Phase(progress: min(max(progress, 0), 1)))
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
                .opacity(open == nil ? 1 - min(max(progress * 2, 0), 1) : 1)
        }
    }

    static func mix(_ from: CGRect, _ to: CGRect, _ progress: Double) -> CGRect {
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * progress }
        return CGRect(
            x: mix(from.minX, to.minX), y: mix(from.minY, to.minY),
            width: max(mix(from.width, to.width), 0), height: max(mix(from.height, to.height), 0)
        )
    }
}
