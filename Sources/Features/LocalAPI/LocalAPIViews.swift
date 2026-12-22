import AppKit
import NesosAPI
import NesosKit
import SwiftUI

extension IslandActivity {
    static func script(
        _ item: ScriptItem, key: String, lifetime: ActivityLifetime, dismiss: @escaping (String) -> Void
    ) -> Self {
        let priority: ActivityPriority = lifetime == .persistent ? .normal : .critical
        return IslandActivity(key: key, priority: priority, lifetime: lifetime, accent: item.tint, compactWidth: 120) {
            HStack(spacing: 7) {
                ScriptGlyph(item: item).frame(width: 17, height: 17)
                Text(verbatim: item.title).lineLimit(1).truncationMode(.tail)
            }
        } trailing: {
            ScriptStatus(item: item)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } expanded: {
            ScriptCard(item: item) { dismiss(key) }
        }
        .bubble { ScriptBubble(item: item) }
        .onStop { dismiss(key) }
        .fitted(to: item.isProgress ? 116 : 94)
        .mood(item.mood)
    }

    static func question(_ request: APIRequest, key: String, answer: @escaping (APIDecision?) -> Void) -> Self {
        let item = ScriptItem(title: request.title ?? "", icon: request.icon ?? "questionmark", color: request.color, state: .waiting)
        return IslandActivity(key: key, priority: .critical, accent: item.tint, compactWidth: 120) {
            HStack(spacing: 7) {
                ScriptGlyph(item: item).frame(width: 17, height: 17)
                Text(verbatim: item.title).lineLimit(1).truncationMode(.tail)
            }
        } trailing: {
            ScriptStatus(item: item)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } expanded: {
            QuestionCard(item: item, details: Invisibles.reveal(request.body ?? ""), answer: answer)
                .id(key)
        }
        .bubble { ScriptBubble(item: item) }
        .mood(.asking)
        .hiddenOnLockScreen()
    }
}

private extension ScriptItem {
    var mood: CompanionMood? {
        switch state {
        case .waiting: .asking
        case .succeeded: .cheering
        case .failed: .hiding
        case .message, .running, .progress: nil
        }
    }
}

private struct ScriptGlyph: View {
    let item: ScriptItem

    var body: some View {
        Image(systemName: item.icon)
            .resizable()
            .scaledToFit()
            .foregroundStyle(item.tint)
    }
}

private struct ScriptBubble: View {
    let item: ScriptItem

    var body: some View {
        if case .progress(let value) = item.state {
            LevelRing(value: value, tint: item.tint, lineWidth: 2.5, label: "\(Int(value * 100))").padding(4)
        } else {
            ScriptGlyph(item: item).frame(width: 16, height: 16)
        }
    }
}

private struct ScriptStatus: View {
    let item: ScriptItem

    var body: some View {
        switch item.state {
        case .message:
            EmptyView()
        case .waiting:
            Text("Needs you").foregroundStyle(item.tint)
        case .running:
            ProgressView().controlSize(.mini).tint(item.tint)
        case .progress(let value):
            HStack(spacing: 6) {
                Text(value, format: .percent.precision(.fractionLength(0))).foregroundStyle(item.tint)
                LevelRing(value: value, tint: item.tint, lineWidth: 2.5).frame(width: 16, height: 16)
            }
        case .succeeded:
            Text("Done").foregroundStyle(.green)
        case .failed:
            Text("Failed").foregroundStyle(.red)
        }
    }
}

private struct ScriptCard: View {
    let item: ScriptItem
    let dismiss: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                ScriptGlyph(item: item)
                    .frame(width: 26, height: 26)
                    .frame(width: 54, height: 54)
                    .background(item.tint.opacity(0.16), in: .rect(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: item.title).font(.system(size: 17, weight: .semibold)).lineLimit(item.body == nil ? 2 : 1)
                    subtitle
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if case .progress(let value) = item.state {
                    Text(value, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 30, weight: .light))
                        .monospacedDigit()
                        .foregroundStyle(item.tint)
                        .contentTransition(.numericText(value: value))
                }
                if let url = item.url {
                    RoundButton(systemImage: "arrow.up.right", help: "Open") {
                        NSWorkspace.shared.open(url)
                        dismiss()
                    }
                }
                RoundButton(systemImage: "xmark", help: "Dismiss", action: dismiss)
            }
            if case .progress(let value) = item.state {
                LevelGauge(value: value, tint: item.tint)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var subtitle: some View {
        if let body = item.body {
            Text(verbatim: body)
        } else {
            switch item.state {
            case .message, .progress: EmptyView()
            case .waiting: Text("Needs your answer")
            case .running:
                HStack(spacing: 5) {
                    Text("Working")
                    Text(item.started, style: .timer).monospacedDigit()
                }
            case .succeeded: Text("Done")
            case .failed: Text("Failed")
            }
        }
    }
}

private struct QuestionCard: View {
    let item: ScriptItem
    let details: String
    let answer: (APIDecision?) -> Void

    @State private var isReady = false

    private var lineCount: Int { details.split(separator: "\n", omittingEmptySubsequences: false).count }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 9) {
                ScriptGlyph(item: item).frame(width: 18, height: 18)
                Text(verbatim: item.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 8)
                if lineCount > 2 {
                    Text("\(lineCount) lines")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                }
                RoundButton(systemImage: "xmark", help: "Answer later, where it was asked", size: 22) { answer(nil) }
            }
            if !details.isEmpty {
                ScrollView {
                    Text(verbatim: details)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                }
                .scrollIndicators(.visible)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: 10, style: .continuous))
            } else {
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                AnswerButton("Deny", isReady: isReady) { answer(.deny) }
                AnswerButton("Allow", isProminent: true, isReady: isReady) { answer(.allow) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            try? await Task.sleep(for: AnswerButton.delay)
            withAnimation(.smooth) { isReady = true }
        }
    }
}
