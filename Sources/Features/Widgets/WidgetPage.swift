import AppKit
import NesosKit
import SwiftUI

struct WidgetPage: View {
    let model: WidgetsModel
    let script: WidgetScript
    /// On the desktop, a right click has them.
    var hasControls = true
    var isTall = false

    @Environment(\.featureHost) private var host

    var body: some View {
        let state = model.states[script.id] ?? .init()
        let canSet = !model.options(of: script.id).isEmpty || state.failure != nil
        WidgetFace(
            content: state.content, failure: state.failure, isRunning: state.isRunning,
            name: model.library.cards[script.id]?.card().name ?? script.name, isTall: isTall,
            press: { button in
                if let url = button.url?.url { NSWorkspace.shared.open(url) }
                if let action = button.action { model.run(script, action: action) }
            },
            choose: { model.run(script, action: $0) },
            submit: { action, text in model.run(script, action: action, text: text) },
            refresh: hasControls ? { model.run(script) } : nil,
            settings: canSet && hasControls ? host.map { host in { host.openSettings(of: "widgets", item: script.id) } } : nil
        )
        .environment(\.widgetImages, model.imageSource(of: script.id))
        .watching(script.id, in: model)
    }
}

/// The page of a widget, live or with the example of its author.
struct WidgetFace: View {
    let content: WidgetContent?
    var failure: WidgetFailure?
    var isRunning = false
    let name: String
    /// The rows go under the value instead of beside it.
    var isTall = false
    var press: (WidgetContent.Action) -> Void = { _ in }
    var choose: (String) -> Void = { _ in }
    /// Without it, the field is only drawn.
    var submit: ((String, String) -> Void)?
    var refresh: (() -> Void)?
    var settings: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint: Color { content?.color?.tint ?? .white }

    var body: some View {
        VStack(spacing: 8) {
            header
            if let failure {
                Text(verbatim: failure.message)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.ink(.soft))
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(10)
                    .background(.surface(.card), in: .rect(cornerRadius: Corner.card, style: .continuous))
            } else if let content {
                let isAlone = content.text == nil && content.rows?.isEmpty ?? true
                let layout = isTall ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    if let image = content.image {
                        WidgetImage(url: image.url, maximumWidth: isTall ? 280 : 130, height: isTall ? 120 : 96, radius: 10)
                            .frame(maxWidth: isTall ? .infinity : nil, maxHeight: isTall ? nil : .infinity, alignment: .topLeading)
                    }
                    if content.hasValues {
                        Summary(content: content, tint: tint, isAlone: isAlone || isTall)
                            .frame(height: isTall && !isAlone ? (content.points.isEmpty ? 76 : 120) : nil)
                    }
                    if content.text != nil || content.rows?.isEmpty == false {
                        RowList(text: content.text?.text, rows: content.rows ?? [], tint: tint, choose: choose)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(arrival)
            } else {
                WidgetSkeleton(isTall: isTall).transition(arrival)
            }
            if let input = content?.input { InputLine(input: input, tint: tint, isRunning: isRunning, submit: submit) }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.smooth(duration: reduceMotion ? 0.25 : 0.4), value: content)
    }

    private var arrival: AnyTransition { reduceMotion ? .opacity : AnyTransition(.blurReplace) }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: failure == nil ? Symbol.valid(content?.icon) ?? "curlybraces" : "exclamationmark.triangle.fill")
                .foregroundStyle(failure == nil ? tint : .orange)
                .frame(width: 18)
            Text(verbatim: content?.title?.text ?? name).lineLimit(1)
            Spacer(minLength: 8)
            if failure == nil {
                ForEach(Array((content?.buttons ?? []).enumerated()), id: \.offset) { _, button in
                    PillButton(title: button.title.text) { press(button) }
                }
            }
            if let settings { RoundButton(systemImage: "gearshape.fill", help: "Widget settings", size: 22, action: settings) }
            if let refresh {
                RoundButton(systemImage: "arrow.clockwise", help: "Refresh", size: 22, isTurning: isRunning, action: refresh)
            }
        }
        .font(.system(size: 14, weight: .semibold))
        .frame(height: 24)
    }
}

private extension View {
    /// Tells the model that someone can see this widget, so that it keeps its rhythm.
    func watching(_ id: String, in model: WidgetsModel) -> some View {
        onAppear { model.watch(id) }.onDisappear { model.unwatch(id) }
    }
}

enum Symbol {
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
                .background(.surface(isHovering ? .raised : .control), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .onHover { isHovering = $0 }
        .animation(.snappy(duration: 0.15), value: isHovering)
    }
}

private struct Summary: View {
    let content: WidgetContent
    let tint: Color
    let isAlone: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if content.value != nil || content.until != nil {
                WidgetValue(content.value?.text, until: content.until?.date)
                    .font(.system(size: 30, weight: .light))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(tint)
            }
            if let caption = content.caption {
                Text(verbatim: caption.text)
                    .font(.system(size: 12))
                    .foregroundStyle(.ink(.soft))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            if !content.points.isEmpty { TrendLine(points: content.points, tint: tint) }
            if let progress = content.progress { LevelGauge(value: progress, tint: tint) }
        }
        .frame(maxWidth: isAlone ? .infinity : 150, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct InputLine: View {
    let input: WidgetContent.Input
    let tint: Color
    let isRunning: Bool
    let submit: ((String, String) -> Void)?

    @State private var text = ""

    private var placeholder: String { input.placeholder?.text ?? String(localized: "Type here") }

    var body: some View {
        HStack(spacing: 8) {
            if let submit {
                IslandTextField(placeholder, text: $text) { typed in
                    Feedback.play(.tick)
                    submit(input.action, typed)
                    text = ""
                }
            } else {
                Text(verbatim: placeholder).font(.system(size: 12, weight: .medium)).foregroundStyle(.ink(.faint)).lineLimit(1)
                Spacer(minLength: 0)
            }
            if isRunning, submit != nil {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: "return").font(.system(size: 10, weight: .bold)).foregroundStyle(text.isEmpty ? AnyShapeStyle(.ink(.faint)) : AnyShapeStyle(tint))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(.surface(.control), in: .rect(cornerRadius: Corner.row, style: .continuous))
    }
}

private struct RowList: View {
    let text: String?
    let rows: [WidgetContent.Row]
    let tint: Color
    let choose: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                if let text {
                    Text(verbatim: text).font(.system(size: 13)).foregroundStyle(.ink(.strong))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(WidgetContent.keyed(rows)) { keyed in
                    entry(keyed.row)
                        // The icon and the digits change on their own, but travel with their row.
                        .geometryGroup()
                        .transition(.opacity)
                }
            }
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private func entry(_ row: WidgetContent.Row) -> some View {
        if let url = row.url?.url {
            Button { NSWorkspace.shared.open(url) } label: { line(row, isLink: true) }
                .buttonStyle(PressStyle())
        } else if let action = row.action {
            Button {
                Feedback.play(.tick)
                choose(action)
            } label: { line(row, isLink: false) }
                .buttonStyle(PressStyle())
        } else {
            line(row, isLink: false)
        }
    }

    /// Beside the value there is little room: the words count more than the whole image.
    @ViewBuilder
    private func line(_ row: WidgetContent.Row, isLink: Bool) -> some View {
        if row.image == nil {
            line(row, isLink: isLink, isNarrow: false)
        } else {
            ViewThatFits(in: .horizontal) {
                line(row, isLink: isLink, isNarrow: false)
                line(row, isLink: isLink, isNarrow: true)
            }
        }
    }

    private func line(_ row: WidgetContent.Row, isLink: Bool, isNarrow: Bool) -> some View {
        HStack(spacing: 8) {
            if let image = row.image {
                WidgetImage(url: image.url, maximumWidth: isNarrow ? 28 : 76, height: 28, radius: 5, isCut: isNarrow)
            } else if let icon = Symbol.valid(row.icon) {
                Image(systemName: icon).foregroundStyle(row.color?.tint ?? tint).frame(width: 16)
            }
            Text(verbatim: row.label.text).lineLimit(1)
            Spacer(minLength: 8)
            if let progress = row.progress {
                LevelGauge(value: progress, tint: row.color?.tint ?? tint).frame(width: 60)
            }
            if row.value != nil || row.until != nil {
                WidgetValue(row.value?.text, until: row.until?.date).monospacedDigit().lineLimit(1)
                    .foregroundStyle(row.color.map { AnyShapeStyle($0.tint) } ?? AnyShapeStyle(.ink(.soft)))
                    .layoutPriority(row.image == nil ? 0 : 1)
            }
            if isLink {
                Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.ink(.faint))
            }
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.leading, row.image == nil ? 10 : 4)
        .padding(.trailing, 10)
        .frame(height: row.image == nil ? 26 : 36)
        .background(.surface(.card), in: .rect(cornerRadius: Corner.row, style: .continuous))
        .contentShape(.rect)
    }
}

struct ScriptTile: View {
    let model: WidgetsModel
    let script: WidgetScript
    let size: HomeTile.Size

    var body: some View {
        let state = model.states[script.id] ?? .init()
        WidgetTile(content: state.content, failure: state.failure, name: script.name, size: size)
            .watching(script.id, in: model)
    }
}

/// The value of a widget, or its first line.
struct WidgetTile: View {
    let content: WidgetContent?
    var failure: WidgetFailure?
    let name: String
    let size: HomeTile.Size

    var body: some View {
        HStack(spacing: 0) {
            face
            if size == .full { lines }
        }
    }

    /// Up to two lines beside the value. The first is already there when the widget has no value.
    @ViewBuilder
    private var lines: some View {
        let rows = (content?.rows ?? []).dropFirst(content?.value == nil && content?.until == nil ? 1 : 0).prefix(2)
        if !rows.isEmpty {
            VStack(spacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 6) {
                        Text(verbatim: row.label.text).foregroundStyle(.ink(.soft))
                        Spacer(minLength: 4)
                        if row.value != nil || row.until != nil { WidgetValue(row.value?.text, until: row.until?.date).monospacedDigit().foregroundStyle(row.color?.tint ?? .white) }
                    }
                }
            }
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(maxWidth: 170)
        }
    }

    @ViewBuilder
    private var face: some View {
        let row = content?.value == nil && content?.until == nil ? content?.rows?.first : nil
        let tint = content?.color?.tint ?? .white
        let detail = row != nil ? row?.label : content?.caption
        TileFace(
            systemImage: failure == nil ? Symbol.valid(content?.icon) ?? "curlybraces" : "exclamationmark.triangle.fill",
            tint: failure == nil ? tint : .orange,
            title: Text(verbatim: content?.title?.text ?? name),
            detail: detail.map { Text(verbatim: $0.text) }
        ) {
            HStack(spacing: 8) {
                if content == nil, failure == nil {
                    Capsule().fill(.surface(.control)).frame(width: 44, height: 14).modifier(Breathing())
                } else {
                    WidgetValue(content?.value?.text ?? row?.value?.text, until: content?.until?.date ?? row?.until?.date).foregroundStyle(tint)
                }
                if size != .small, let content, !content.points.isEmpty { TrendLine(points: content.points, tint: tint) }
            }
        }
    }
}
