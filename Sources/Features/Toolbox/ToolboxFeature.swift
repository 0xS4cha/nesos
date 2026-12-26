import AppKit
import NesosKit
import SwiftUI

public final class ToolboxFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "toolbox",
        name: "Toolbox",
        systemImage: "wrench.and.screwdriver.fill",
        summary: "Keep the Mac awake, pick a colour on screen, and lock the keyboard to clean it.",
        category: .tools,
        tint: .orange
    )

    static let showsAwake = Setting.feature("toolbox", "awake", default: true)
    static let showsPicker = Setting.feature("toolbox", "picker", default: true)
    static let showsCleaning = Setting.feature("toolbox", "cleaning", default: true)

    private let awake = AwakeModel()
    private let picker = ColorPickerModel()
    private let cleaning = CleaningSession()

    public init() {}

    public func makeHomeWidget() -> AnyView? {
        AnyView(ToolboxPage(awake: awake, picker: picker, cleaning: cleaning))
    }

    public func makeHomeTiles() -> [HomeTile] {
        [HomeTile(id: "awake", title: String(localized: "Stay awake"), systemImage: "cup.and.saucer.fill") { [awake] _ in
            AwakeTile(awake: awake)
        }]
    }

    public var settingsTexts: [LocalizedStringResource] {
        ["Stay awake", "Colour picker", "Copy colours as", "Clear Colour History", "Cleaning mode", "Cleaning lasts"]
    }

    public func makeSettingsView() -> AnyView? {
        AnyView(ToolboxSettings(picker: picker))
    }

    public var commands: [FeatureCommand] {
        [
            FeatureCommand(id: "toolbox.awake", title: String(localized: "Stay awake, or stop"), systemImage: "cup.and.saucer.fill") { [awake] in
                awake.toggle()
            },
            FeatureCommand(id: "toolbox.colour", title: String(localized: "Pick a colour"), systemImage: "eyedropper") { [picker] in
                picker.pick()
            },
        ]
    }

    public var permissions: [Permission] {
        [Permission(
            id: "accessibility",
            title: "Accessibility",
            reason: "To catch the volume and brightness keys, mute calls from the call app itself, and stop a screen recording.",
            systemImage: "accessibility",
            isGranted: { AXIsProcessTrusted() },
            request: { Permission.requestAccessibility() }
        )]
    }

    public func run(in context: IslandContext) async {
        awake.context = context
        awake.page = makeHomeWidget()
        picker.context = context
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3600))
        }
        awake.set(.off)
        cleaning.stop()
    }
}

private struct AwakeTile: View {
    let awake: AwakeModel

    var body: some View {
        Button(action: awake.toggle) {
            TileFace(
                systemImage: awake.isOn ? "cup.and.saucer.fill" : "cup.and.saucer", tint: AwakeModel.tint, title: Text("Stay awake")
            ) {
                Group {
                    switch awake.mode {
                    case .off: Text("Off").foregroundStyle(.ink(.quiet))
                    case .always: Text("On")
                    case .until(let end): CountdownText(until: end)
                    }
                }
                .foregroundStyle(AwakeModel.tint)
            }
        }
        .buttonStyle(PressStyle())
    }
}

private struct ToolboxPage: View {
    let awake: AwakeModel
    let picker: ColorPickerModel
    let cleaning: CleaningSession

    @AppStorage(ToolboxFeature.showsAwake.key) private var showsAwake = ToolboxFeature.showsAwake.defaultValue
    @AppStorage(ToolboxFeature.showsPicker.key) private var showsPicker = ToolboxFeature.showsPicker.defaultValue
    @AppStorage(ToolboxFeature.showsCleaning.key) private var showsCleaning = ToolboxFeature.showsCleaning.defaultValue
    @AppStorage(CleaningSession.duration.key) private var cleaningSeconds = CleaningSession.duration.defaultValue

    var body: some View {
        HStack(spacing: 10) {
            if showsAwake { awakeTile }
            if showsPicker { pickerTile }
            if showsCleaning { cleaningTile }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 6)
    }

    private var awakeTile: some View {
        Tile(symbol: awake.isOn ? "cup.and.saucer.fill" : "cup.and.saucer", tint: AwakeModel.tint, isOn: awake.isOn, action: awake.toggle) {
            Text("Stay awake")
        } detail: {
            switch awake.mode {
            case .off: Text("Off")
            case .always: Text("Until you stop it")
            case .until(let end): Text(timerInterval: Date.now...max(end, .now), countsDown: true)
            }
        } controls: {
            if awake.isOn {
                Button { awake.set(.off) } label: {
                    Label("Stop", systemImage: "stop.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 24)
                        .background(AwakeModel.tint, in: .capsule)
                }
                .buttonStyle(.plain)
            } else { HStack(spacing: 4) {
                Chip(title: "15 m") { awake.keepAwake(for: 15) }
                Chip(title: "1 h") { awake.keepAwake(for: 60) }
                Chip(title: "∞") { awake.set(.always) }
            } }
        }
    }

    private var pickerTile: some View {
        Tile(symbol: "eyedropper", tint: .cyan, isOn: false, action: picker.pick) {
            Text("Pick a colour")
        } detail: {
            Text(picker.colors.first ?? String(localized: "Any pixel on screen"))
        } controls: {
            HStack(spacing: 4) {
                ForEach(picker.colors.prefix(5), id: \.self) { hex in
                    Button { picker.copy(hex) } label: {
                        Circle()
                            .fill(ColorPickerModel.color(hex))
                            .overlay(Circle().strokeBorder(.ink(.faint)))
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                    .help(hex)
                }
            }
            .frame(height: 22)
        }
    }

    private var cleaningTile: some View {
        Tile(symbol: "sparkles", tint: .mint, isOn: cleaning.isRunning, action: cleaning.start) {
            Text("Clean")
        } detail: {
            Text("Keys off for \(cleaningSeconds) s")
        } controls: {
            Text("Hold Esc to stop")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .frame(height: 22)
        }
    }
}

private struct Tile<Title: View, Detail: View, Controls: View>: View {
    let symbol: String
    let tint: Color
    let isOn: Bool
    let action: () -> Void
    @ViewBuilder let title: Title
    @ViewBuilder let detail: Detail
    @ViewBuilder let controls: Controls

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isOn ? .black : tint)
                        .frame(width: 34, height: 34)
                        .background(isOn ? tint : tint.opacity(0.18), in: .circle)
                    title.font(.system(size: 13, weight: .semibold))
                    detail
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            controls
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.surface(isOn ? .control : .card), in: .rect(cornerRadius: Corner.card, style: .continuous))
        .animation(.snappy, value: isOn)
    }
}

private struct Chip: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(.surface(.control), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

private struct ToolboxSettings: View {
    let picker: ColorPickerModel

    @AppStorage(ToolboxFeature.showsAwake.key) private var showsAwake = ToolboxFeature.showsAwake.defaultValue
    @AppStorage(ToolboxFeature.showsPicker.key) private var showsPicker = ToolboxFeature.showsPicker.defaultValue
    @AppStorage(ToolboxFeature.showsCleaning.key) private var showsCleaning = ToolboxFeature.showsCleaning.defaultValue
    @AppStorage(CleaningSession.duration.key) private var cleaningSeconds = CleaningSession.duration.defaultValue
    @AppStorage(ColorPickerModel.format.key) private var format = ColorPickerModel.format.defaultValue

    var body: some View {
        Toggle("Stay awake", isOn: $showsAwake).findable("Stay awake")
        Toggle("Colour picker", isOn: $showsPicker).findable("Colour picker")
        Picker("Copy colours as", selection: $format) {
            Text("Hex").tag(ColorFormat.hex.rawValue)
            Text("RGB").tag(ColorFormat.rgb.rawValue)
            Text("HSL").tag(ColorFormat.hsl.rawValue)
        }
        .findable("Copy colours as")
        .disabled(!showsPicker)
        Button("Clear Colour History", action: picker.clear).findable("Clear Colour History")
            .disabled(picker.colors.isEmpty)
        Toggle("Cleaning mode", isOn: $showsCleaning).findable("Cleaning mode")
        Picker("Cleaning lasts", selection: $cleaningSeconds) {
            Text("30 seconds").tag(30)
            Text("1 minute").tag(60)
            Text("2 minutes").tag(120)
        }
        .findable("Cleaning lasts")
        .disabled(!showsCleaning)
    }
}
