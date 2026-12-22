import NesosKit
import SwiftUI

extension Build.State {
    var tint: Color {
        switch self {
        case .running: .yellow
        case .passed: .green
        case .failed: .red
        case .stopped: .gray
        }
    }

    var symbol: String {
        switch self {
        case .running: "arrow.triangle.2.circlepath"
        case .passed: "checkmark.circle.fill"
        case .failed: "xmark.circle.fill"
        case .stopped: "slash.circle.fill"
        }
    }
}

extension IslandActivity {
    static func build(_ build: Build, model: GitHubModel, lifetime: ActivityLifetime) -> Self {
        IslandActivity(
            key: build.id, priority: lifetime == .persistent ? .normal : .critical, lifetime: lifetime,
            accent: build.state.tint, compactWidth: 110
        ) {
            HStack(spacing: 7) {
                BuildGlyph(state: build.state).frame(width: 16, height: 16)
                Text(verbatim: build.name).lineLimit(1).truncationMode(.tail)
            }
        } trailing: {
            BuildStatus(build: build).frame(maxWidth: .infinity, alignment: .trailing)
        } expanded: {
            BuildCard(build: build, model: model)
        }
        .bubble { BuildGlyph(state: build.state).frame(width: 16, height: 16) }
        .onStop { model.hide(build) }
        .fitted(to: 94)
        .peek { Text(verbatim: model.steps[build.id]?.name ?? build.title) }
        .arriving(with: build.state == .failed ? .shake : build.state == .passed ? .wave : nil)
        .mood(build.state == .failed ? .hiding : build.state == .passed ? .cheering : nil)
        .hiddenOnLockScreen()
    }
}

private struct BuildGlyph: View {
    let state: Build.State

    var body: some View {
        if state == .passed {
            DrawnCheck(tint: state.tint)
        } else {
            Image(systemName: state.symbol)
                .resizable()
                .scaledToFit()
                .foregroundStyle(state.tint)
                .symbolEffect(.pulse, isActive: state == .running)
        }
    }
}

private struct BuildStatus: View {
    let build: Build

    var body: some View {
        switch build.state {
        case .running: Text(build.started, style: .timer).monospacedDigit().multilineTextAlignment(.trailing).foregroundStyle(.yellow)
        case .passed: Text("Passed").foregroundStyle(.green)
        case .failed: Text("Failed").foregroundStyle(.red)
        case .stopped: Text("Cancelled").foregroundStyle(.secondary)
        }
    }
}

private struct BuildCard: View {
    let build: Build
    let model: GitHubModel

    var body: some View {
        HStack(spacing: 14) {
            BuildGlyph(state: build.state)
                .frame(width: 26, height: 26)
                .frame(width: 54, height: 54)
                .background(build.state.tint.opacity(0.16), in: .rect(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: build.name).font(.system(size: 17, weight: .semibold))
                    if let branch = build.branch {
                        Text(verbatim: branch).font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                    }
                }
                .lineLimit(1)
                Text(verbatim: model.steps[build.id]?.name ?? build.title)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            BuildStatus(build: build).font(.system(size: 13, weight: .medium)).fixedSize()
            RoundButton(systemImage: "arrow.up.right", help: "Open on GitHub") {
                model.open(build)
                if build.state != .running { model.context?.dismiss(build.id) }
            }
            RoundButton(systemImage: "xmark", help: "Dismiss") { model.hide(build) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct BuildsPage: View {
    let model: GitHubModel

    var body: some View {
        if model.builds.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "checkmark.seal").font(.system(size: 26))
                switch model.status {
                case .failed(.signedOut): Text("Sign in first: gh auth login")
                case .failed: Text("Could not reach GitHub")
                case .off, .connecting: Text("Connecting…")
                case .connected: Text("Your next push shows here.")
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(.white.opacity(0.5))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(model.builds) { build in
                        Button { model.open(build) } label: { BuildRow(build: build) }
                            .buttonStyle(PressStyle())
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct BuildRow: View {
    let build: Build

    var body: some View {
        HStack(spacing: 10) {
            BuildGlyph(state: build.state).frame(width: 15, height: 15)
            Text(verbatim: build.name).font(.system(size: 12, weight: .semibold)).lineLimit(1).layoutPriority(1)
            Text(verbatim: build.title).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            Spacer(minLength: 4)
            Group {
                if build.state == .running {
                    Text(build.started, style: .timer)
                } else {
                    Text(build.ended, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                }
            }
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.5))
            .fixedSize()
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 9, style: .continuous))
        .contentShape(.rect)
    }
}
