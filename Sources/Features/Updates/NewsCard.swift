import NesosKit
import SwiftUI

extension IslandActivity {
    static func news(_ model: NewsModel) -> Self {
        IslandActivity(key: "news", priority: .high, accent: .purple, compactWidth: 100) {
            Image(systemName: "sparkles").foregroundStyle(.purple)
        } trailing: {
            Text("What’s New")
        } expanded: {
            NewsCard(model: model)
        }
        .fitted(to: 136)
        .hiddenOnLockScreen()
    }
}

private struct NewsCard: View {
    let model: NewsModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            if let novelty = model.current {
                HStack(spacing: 16) {
                    NoveltyScene(scene: novelty.scene)
                        .frame(width: 104, height: 70)
                        .background(.surface(.raised), in: .rect(cornerRadius: 16))
                        .clipShape(.rect(cornerRadius: 16))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(novelty.title).font(.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        Text(novelty.text)
                            .font(.system(size: 12))
                            .foregroundStyle(.ink(.soft))
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(novelty.id)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .offset(x: 30).combined(with: .opacity), removal: .offset(x: -30).combined(with: .opacity)
                ))
            }
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    ForEach(model.novelties.indices, id: \.self) { index in
                        Capsule()
                            .fill(index == model.index ? Color.white : Color.white.opacity(0.25))
                            .frame(width: index == model.index ? 14 : 5, height: 5)
                    }
                }
                .frame(width: 104)
                .accessibilityHidden(true)
                AnswerButton("Settings", isReady: true) { model.openSettings() }
                AnswerButton(model.isLast ? "Done" : "Next", isProminent: true, isReady: true) {
                    withAnimation(.snappy) { model.next() }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { model.markSeen(version: UpdatesModel.currentVersion) }
    }
}

/// A small loop that shows the novelty at work.
struct NoveltyScene: View {
    let scene: Novelty.Scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        switch scene {
        case .companion: DancingCompanion()
        case .copies: loop([0, 1, 2]) { CopiesScene(step: $0) }
        case .shelf: loop([0, 1]) { ShelfScene(step: $0) }
        case .profiles: loop([0, 1]) { ProfilesScene(step: $0) }
        case .search: loop([0, 1, 2]) { SearchScene(step: $0) }
        }
    }

    /// Without motion, the last step tells the most.
    @ViewBuilder
    private func loop(_ steps: [Int], @ViewBuilder content: @escaping (Int) -> some View) -> some View {
        if reduceMotion {
            content(steps.last ?? 0)
        } else {
            PhaseAnimator(steps) { content($0) } animation: { _ in .spring(duration: 0.5, bounce: 0.3).delay(1) }
        }
    }
}

private struct DancingCompanion: View {
    @AppStorage(CompanionSettings.name.key) private var name = CompanionSettings.name.defaultValue
    @AppStorage(CompanionSettings.color.key) private var color = CompanionSettings.color.defaultValue
    @State private var since = Date.now

    var body: some View {
        let color = CompanionColor(rawValue: color) ?? .violet
        // Black on black would only leave its eyes.
        CompanionFigure(mood: .listening, since: since, gesture: .sway, paint: (color == .black ? .violet : color).paint, name: name, showsName: false)
            .offset(y: 4)
    }
}

private struct CopiesScene: View {
    let step: Int

    var body: some View {
        ZStack {
            item(0) { Image(systemName: "link").foregroundStyle(.cyan) }
            item(1) { Image(systemName: "mappin.and.ellipse").foregroundStyle(.orange) }
            item(2) {
                RoundedRectangle(cornerRadius: 9)
                    .fill(LinearGradient(colors: [.purple, .pink], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 34, height: 34)
            }
        }
        .font(.system(size: 28, weight: .semibold))
    }

    private func item(_ index: Int, @ViewBuilder content: () -> some View) -> some View {
        content()
            .scaleEffect(step == index ? 1 : 0.4)
            .opacity(step == index ? 1 : 0)
    }
}

private struct ShelfScene: View {
    let step: Int

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "photo.fill")
                .font(.system(size: 28))
                .foregroundStyle(.blue)
                .scaleEffect(step == 0 ? 1 : 0.55)
            Text(verbatim: "−" + 0.72.formatted(.percent.precision(.fractionLength(0))))
                .font(.system(size: 13, weight: .bold).monospacedDigit())
                .foregroundStyle(.green)
                .fixedSize()
                .scaleEffect(step == 0 ? 0.4 : 1, anchor: .leading)
                .opacity(step == 0 ? 0 : 1)
        }
    }
}

private struct ProfilesScene: View {
    let step: Int

    var body: some View {
        HStack(spacing: 10) {
            icon("briefcase.fill", tint: .blue, isOn: step == 0)
            icon("play.rectangle.fill", tint: .orange, isOn: step == 1)
        }
    }

    private func icon(_ name: String, tint: Color, isOn: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(isOn ? .white : .white.opacity(0.4))
            .frame(width: 36, height: 36)
            .background(isOn ? tint : .white.opacity(0.1), in: .rect(cornerRadius: 11))
            .scaleEffect(isOn ? 1.08 : 0.88)
    }
}

private struct SearchScene: View {
    let step: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                Capsule().fill(.white.opacity(0.7)).frame(width: step == 0 ? 0 : 26, height: 4)
            }
            .frame(width: 76, height: 14, alignment: .leading)
            ForEach(0..<3) { row in
                let isFound = step == 2 && row == 1
                RoundedRectangle(cornerRadius: 3)
                    .fill(isFound ? Color.yellow : .white.opacity(0.18))
                    .frame(width: 76, height: 8)
                    .scaleEffect(isFound ? 1.08 : 1)
            }
        }
    }
}
