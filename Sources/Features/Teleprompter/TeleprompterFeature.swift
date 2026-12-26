import AppKit
import AVFoundation
import NesosKit
import SwiftUI

public final class TeleprompterFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "teleprompter",
        name: "Teleprompter",
        systemImage: "text.aligncenter",
        summary: "Your text scrolls right under the camera, so that you read while looking at people.",
        category: .communication,
        tint: .cyan
    )

    private let model = TeleprompterModel()

    public init() {}

    public func run(in context: IslandContext) async {
        model.context = context
        await untilCancelled()
        model.stop()
    }

    public func makeHomeWidget() -> AnyView? { AnyView(TeleprompterPage(model: model)) }
    public var settingsTexts: [LocalizedStringResource] { ["Moves", "Pace", "Text size", "Hide it from shared screens"] }

    public func makeSettingsView() -> AnyView? { AnyView(TeleprompterSettings(model: model)) }

    public var commands: [FeatureCommand] {
        [
            FeatureCommand(id: "teleprompter.toggle", title: String(localized: "Start or pause the teleprompter"), systemImage: "playpause.fill") { [model] in
                model.toggle()
            },
            FeatureCommand(id: "teleprompter.stop", title: String(localized: "Stop the teleprompter"), systemImage: "stop.fill") { [model] in
                model.stop()
            },
            FeatureCommand(id: "teleprompter.faster", title: String(localized: "Teleprompter faster"), systemImage: "hare.fill") { [model] in
                model.changePace(by: 10)
            },
            FeatureCommand(id: "teleprompter.slower", title: String(localized: "Teleprompter slower"), systemImage: "tortoise.fill") { [model] in
                model.changePace(by: -10)
            },
        ]
    }

    public var permissions: [Permission] {
        guard TeleprompterModel.followsVoice.value else { return [] }
        return [Permission(
            id: "microphone",
            title: "Microphone",
            reason: "To move the teleprompter while you speak. Only the level is read, nothing is recorded.",
            systemImage: "mic.fill",
            isGranted: { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized },
            request: {
                if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                    Task { _ = await AVCaptureDevice.requestAccess(for: .audio) }
                } else {
                    Permission.openPrivacySettings("Privacy_Microphone")
                }
            }
        )]
    }
}

extension IslandActivity {
    static let promptWidth: CGFloat = 420

    static func prompt(_ model: TeleprompterModel, fontSize: CGFloat, isHidden: Bool) -> Self {
        IslandActivity(key: "prompt", priority: .high, compactWidth: 58) {
            PromptState(model: model)
        } trailing: {
            PromptTimeLeft(model: model).frame(maxWidth: .infinity, alignment: .trailing)
        } expanded: {
            PromptControls(model: model)
        }
        .banner(width: promptWidth, height: (PromptLines.lineHeight(fontSize) * 3).rounded() + 12) {
            PromptBanner(model: model, fontSize: fontSize)
        }
        .onStop { model.stop() }
        .hiddenOnLockScreen()
        .hiddenFromCapture(isHidden)
    }
}

private struct PromptState: View {
    let model: TeleprompterModel

    var body: some View {
        Group {
            switch model.phase {
            case .countdown(let left):
                Text(verbatim: "\(left)").contentTransition(.numericText(countsDown: true)).animation(.snappy, value: left)
            case .paused: Image(systemName: "pause.fill")
            case .playing where TeleprompterModel.followsVoice.value && !model.lacksMicrophone:
                Image(systemName: "waveform").opacity(model.isSpeaking ? 1 : 0.4)
            case .playing, .off: Image(systemName: "text.aligncenter")
            }
        }
        .foregroundStyle(TeleprompterModel.tint)
    }
}

private struct PromptTimeLeft: View {
    let model: TeleprompterModel

    var body: some View {
        let now = Date.now
        let left = model.scroll.remaining(at: now)
        Group {
            if model.scroll.isMoving {
                Text(timerInterval: now...now.addingTimeInterval(max(left, 0.1)), countsDown: true)
            } else {
                Text(Duration.seconds(left.rounded()).formatted(.time(pattern: .minuteSecond)))
            }
        }
        .monospacedDigit()
        .foregroundStyle(.ink(.soft))
    }
}

private struct PromptBanner: View {
    let model: TeleprompterModel
    let fontSize: CGFloat

    var body: some View {
        PromptLines(text: model.text, fontSize: fontSize, scroll: model.scroll)
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 16)
            }
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 34)
            }
            .onAppear { model.hold(false) }
            .onDisappear { model.hold(true) }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: model.text))
    }
}

/// In the open island while the text runs.
private struct PromptControls: View {
    let model: TeleprompterModel

    @AppStorage(TeleprompterModel.pace.key) private var pace = TeleprompterModel.pace.defaultValue
    @AppStorage(TeleprompterModel.fontSize.key) private var fontSize = TeleprompterModel.fontSize.defaultValue

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                RoundButton(systemImage: "backward.end.fill", help: "Back to the start", size: 32) { model.move(to: 0) }
                RoundButton(systemImage: model.phase == .paused ? "play.fill" : "pause.fill", help: "Play or pause", size: 44) { model.toggle() }
                RoundButton(systemImage: "stop.fill", help: "Stop", size: 32) { model.stop() }
                Spacer()
                PromptTimeLeft(model: model).font(.system(size: 26, weight: .light))
            }
            PromptPosition(model: model)
            HStack(spacing: 10) {
                PromptStepper(value: Text("\(pace) words/min"), less: "tortoise.fill", more: "hare.fill") { model.changePace(by: $0 * 5) }
                PromptStepper(value: Text("\(Int(fontSize)) pt"), less: "textformat.size.smaller", more: "textformat.size.larger") { step in
                    fontSize = min(max(fontSize + Double(step), TeleprompterModel.fontSizes.lowerBound), TeleprompterModel.fontSizes.upperBound)
                    model.refresh()
                }
            }
            Text(model.phase == .paused ? "Paused" : "Goes on when the island closes")
                .font(.system(size: 11)).foregroundStyle(.ink(.quiet))
        }
        .frame(maxHeight: .infinity)
    }
}

private struct PromptPosition: View {
    let model: TeleprompterModel

    var body: some View {
        GeometryReader { proxy in
            let fraction = model.scroll.fraction(at: .now)
            ZStack(alignment: .leading) {
                Capsule().fill(.surface(.control))
                Capsule().fill(TeleprompterModel.tint).frame(width: max(proxy.size.width * fraction, 6))
            }
            .frame(height: 6)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { model.move(to: $0.location.x / max(proxy.size.width, 1)) })
        }
        .frame(height: 14)
        .accessibilityElement()
        .accessibilityLabel("Position in the text")
        .accessibilityValue(Text(model.scroll.fraction(at: .now), format: .percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { direction in
            model.move(to: model.scroll.fraction(at: .now) + (direction == .increment ? 0.05 : -0.05))
        }
    }
}

private struct PromptStepper: View {
    let value: Text
    let less: String
    let more: String
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            button(less, -1)
            value.font(.system(size: 12, weight: .semibold)).monospacedDigit().lineLimit(1).frame(maxWidth: .infinity)
            button(more, 1)
        }
        .frame(height: 30)
        .background(.surface(.control), in: .capsule)
    }

    private func button(_ systemImage: String, _ step: Int) -> some View {
        RepeatButton { change(step) } label: {
            Image(systemName: systemImage).font(.system(size: 12)).foregroundStyle(.ink(.soft)).frame(width: 40, height: 30)
        }
    }
}

/// The page of the feature while nothing runs.
private struct TeleprompterPage: View {
    let model: TeleprompterModel

    @AppStorage(TeleprompterModel.script.key) private var script = TeleprompterModel.script.defaultValue
    @Environment(\.featureHost) private var host

    var body: some View {
        let isEmpty = PromptText.words(in: script) == 0
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if isEmpty {
                    Text("Paste your text here, and it will scroll right under the camera.").foregroundStyle(.ink(.quiet))
                } else {
                    Text(verbatim: script.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            .font(.system(size: 14, weight: .medium))
            .lineLimit(4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack(spacing: 8) {
                AnswerButton("Paste", isReady: true) {
                    guard let text = NSPasteboard.general.string(forType: .string), PromptText.words(in: text) > 0 else { return }
                    script = text
                }
                AnswerButton("Edit", isReady: true) { host?.openSettings(of: "teleprompter") }
                AnswerButton("Start", isProminent: true, isReady: !isEmpty) { model.start(script) }
            }
        }
        .padding(.vertical, 6)
    }
}

private struct TeleprompterSettings: View {
    let model: TeleprompterModel

    @AppStorage(TeleprompterModel.script.key) private var script = TeleprompterModel.script.defaultValue
    @AppStorage(TeleprompterModel.pace.key) private var pace = TeleprompterModel.pace.defaultValue
    @AppStorage(TeleprompterModel.fontSize.key) private var fontSize = TeleprompterModel.fontSize.defaultValue
    @AppStorage(TeleprompterModel.followsVoice.key) private var followsVoice = TeleprompterModel.followsVoice.defaultValue
    @AppStorage(TeleprompterModel.hides.key) private var hides = TeleprompterModel.hides.defaultValue

    var body: some View {
        let words = PromptText.words(in: script)
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: $script)
                .font(.system(size: 14))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 170)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Corner.row))
                .accessibilityLabel("Text")
            HStack {
                Text("\(words) words, about \(Duration.seconds(PromptText.duration(words: words, perMinute: pace).rounded()).formatted(.time(pattern: .minuteSecond)))")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if model.isOn {
                    Button("Stop") { model.stop() }
                } else {
                    Button("Start") { model.start(script) }.disabled(words == 0)
                }
            }
        }
        Picker("Moves", selection: $followsVoice) {
            Text("At a steady pace").tag(false)
            Text("While I speak").tag(true)
        }
        .findable("Moves")
        Slider(value: Binding { Double(pace) } set: { pace = Int($0) }, in: 60...260, step: 5) {
            Text("Pace")
            Text("\(pace) words/min").monospacedDigit()
        }
        .findable("Pace")
        Slider(value: $fontSize, in: TeleprompterModel.fontSizes, step: 1) {
            Text("Text size")
            Text("\(Int(fontSize)) pt").monospacedDigit()
        }
        .findable("Text size")
        Toggle(isOn: $hides) {
            Text("Hide it from shared screens")
            Text("The whole island stays out of recordings and screenshots while the text runs. Check with your call app before you count on it.")
        }
        .findable("Hide it from shared screens")
        Text("Rest the pointer on the text to pause it and see its controls. Settings › Shortcuts has keys to start, pause and change the pace.")
            .font(.caption).foregroundStyle(.secondary)
            .onChange(of: [AnyHashable(pace), fontSize, followsVoice, hides]) { model.refresh() }
    }
}
