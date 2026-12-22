import AppKit
import NesosKit
import SwiftUI

struct WidgetPage: View {
    let model: WidgetsModel
    let script: WidgetScript

    private var state: WidgetsModel.State { model.states[script.id] ?? .init() }
    private var tint: Color { state.content?.color?.tint ?? .white }

    var body: some View {
        VStack(spacing: 8) {
            header
            if let failure = state.failure {
                Text(verbatim: failure.message)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(10)
                    .background(.white.opacity(0.06), in: .rect(cornerRadius: 12, style: .continuous))
            } else if let content = state.content {
                HStack(spacing: 12) {
                    if content.hasSummary { Summary(content: content, tint: tint, isAlone: content.rows?.isEmpty ?? true) }
                    if let rows = content.rows, !rows.isEmpty { RowList(rows: rows, tint: tint) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: state.failure == nil ? Symbol.valid(state.content?.icon) ?? "curlybraces" : "exclamationmark.triangle.fill")
                .foregroundStyle(state.failure == nil ? tint : .orange)
                .frame(width: 18)
            Text(verbatim: state.content?.title?.text ?? script.name).lineLimit(1)
            Spacer(minLength: 8)
            if state.failure == nil {
                ForEach(Array((state.content?.buttons ?? []).enumerated()), id: \.offset) { _, button in
                    PillButton(title: button.title.text) {
                        if let url = button.url?.url { NSWorkspace.shared.open(url) }
                        if let action = button.action { model.run(script, action: action) }
                    }
                }
            }
            RoundButton(systemImage: "arrow.clockwise", help: "Refresh", size: 22) { model.run(script) }
                .opacity(state.isRunning ? 0.4 : 1)
        }
        .font(.system(size: 14, weight: .semibold))
        .frame(height: 24)
    }
}

private enum Symbol {
    static func valid(_ name: String?) -> String? {
        guard let name, NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil else { return nil }
        return name
    }
}

private struct PillButton: View {
    let title: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button {
            Feedback.play(.tick)
            action()
        } label: {
            Text(verbatim: title)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 22)
                .background(.white.opacity(isHovering ? 0.22 : 0.12), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .onHover { isHovering = $0 }
    }
}

private struct Summary: View {
    let content: WidgetContent
    let tint: Color
    let isAlone: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let value = content.value {
                Text(verbatim: value.text)
                    .font(.system(size: 30, weight: .light))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(tint)
            }
            if let caption = content.caption {
                Text(verbatim: caption.text)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            if !content.points.isEmpty { Line(points: content.points, tint: tint) }
            if let progress = content.progress { LevelGauge(value: progress, tint: tint) }
        }
        .frame(maxWidth: isAlone ? .infinity : 150, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct RowList: View {
    let rows: [WidgetContent.Row]
    let tint: Color

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    if let url = row.url?.url {
                        Button { NSWorkspace.shared.open(url) } label: { line(row, isLink: true) }
                            .buttonStyle(PressStyle())
                    } else {
                        line(row, isLink: false)
                    }
                }
            }
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
    }

    private func line(_ row: WidgetContent.Row, isLink: Bool) -> some View {
        HStack(spacing: 8) {
            if let icon = Symbol.valid(row.icon) {
                Image(systemName: icon).foregroundStyle(row.color?.tint ?? tint).frame(width: 16)
            }
            Text(verbatim: row.label.text).lineLimit(1)
            Spacer(minLength: 8)
            if let progress = row.progress {
                LevelGauge(value: progress, tint: row.color?.tint ?? tint).frame(width: 60)
            }
            if let value = row.value {
                Text(verbatim: value.text).monospacedDigit().lineLimit(1)
                    .foregroundStyle(row.color?.tint ?? .white.opacity(0.6))
            }
            if isLink {
                Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.4))
            }
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 8, style: .continuous))
        .contentShape(.rect)
    }
}

private struct Line: View {
    let points: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                let step = proxy.size.width / CGFloat(max(points.count - 1, 1))
                path.addLines(points.enumerated().map { CGPoint(x: CGFloat($0) * step, y: proxy.size.height * (1 - $1)) })
            }
            .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .frame(minHeight: 20)
    }
}
