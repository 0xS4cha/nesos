import AppKit
import NesosKit
import SwiftUI

struct AppearanceSettingsView: View {
    @AppStorage(IslandSettings.style.key) private var style = IslandSettings.style.defaultValue
    @AppStorage(IslandSettings.look.key) private var look = IslandSettings.look.defaultValue
    @AppStorage(IslandSettings.widgetStyle.key) private var widgetStyle = IslandSettings.widgetStyle.defaultValue
    @AppStorage(IslandSettings.showsAccentOutline.key)
    private var showsAccentOutline = IslandSettings.showsAccentOutline.defaultValue
    @AppStorage(IslandSettings.headerClock.key) private var headerClock = IslandSettings.headerClock.defaultValue
    @AppStorage(IslandSettings.levelStyle.key) private var levelStyle = IslandSettings.levelStyle.defaultValue
    @AppStorage(IslandSettings.display.key) private var display = IslandSettings.display.defaultValue
    @AppStorage(IslandSettings.expandedWidth.key) private var width = IslandSettings.expandedWidth.defaultValue
    @AppStorage(IslandSettings.expandedHeight.key) private var height = IslandSettings.expandedHeight.defaultValue
    @AppStorage(IslandSettings.notchHeightOffset.key)
    private var notchHeightOffset = IslandSettings.notchHeightOffset.defaultValue
    @AppStorage(IslandSettings.notchWidthOffset.key)
    private var notchWidthOffset = IslandSettings.notchWidthOffset.defaultValue

    var body: some View {
        Form {
            Section {
                Picker("Style", selection: $style) {
                    Text("Automatic").tag(IslandStyle.automatic.rawValue)
                    Text("Attached to the notch").tag(IslandStyle.notch.rawValue)
                    Text("Floating island").tag(IslandStyle.floating.rawValue)
                }
                Picker("Display", selection: $display) {
                    Text("Automatic").tag("automatic")
                    Text("With the menu bar").tag("main")
                    ForEach(NSScreen.screens, id: \.self) { screen in
                        if let id = screen.displayID {
                            Text(screen.localizedName).tag(String(id))
                        }
                    }
                }
            } footer: {
                Text("Automatic attaches the island to the notch, and floats it on screens without one.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Picker("Look", selection: $look) {
                    Text("Minimal black").tag(IslandLook.minimal.rawValue)
                    Text("Glass").tag(IslandLook.glass.rawValue)
                    Text("Classic").tag(IslandLook.classic.rawValue)
                }
                .pickerStyle(.segmented)
                Picker("Widget style", selection: $widgetStyle) {
                    Text("Follow macOS").tag(WidgetStyle.followSystem.rawValue)
                    Divider()
                    Text("Default").tag(WidgetStyle.standard.rawValue)
                    Text("Dark").tag(WidgetStyle.dark.rawValue)
                    Text("Clear").tag(WidgetStyle.clear.rawValue)
                    Text("Tinted").tag(WidgetStyle.tinted.rawValue)
                }
                if look == IslandLook.classic.rawValue {
                    Toggle("Outline with the activity's colour", isOn: $showsAccentOutline)
                }
                Picker("Top-left corner", selection: $headerClock) {
                    Text("Nothing").tag(HeaderClock.hidden.rawValue)
                    Text("Date").tag(HeaderClock.date.rawValue)
                    Text("Time").tag(HeaderClock.time.rawValue)
                    Text("Date and time").tag(HeaderClock.dateAndTime.rawValue)
                }
                Picker("Volume and brightness", selection: $levelStyle) {
                    Text("Bar").tag(LevelStyle.bar.rawValue)
                    Text("Ring").tag(LevelStyle.ring.rawValue)
                    Text("Percentage").tag(LevelStyle.percent.rawValue)
                }
            } header: {
                Text("Look")
            } footer: {
                Text("The widget style is the one in System Settings › Appearance: Clear turns the open island into glass, Tinted colours it with your accent colour.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Open island size") {
                SizeSlider(title: "Width", value: $width, range: 420...640)
                SizeSlider(title: "Height", value: $height, range: 150...260)
            }
            Section {
                SizeSlider(title: "Height", value: $notchHeightOffset, range: -4...4, signed: true)
                SizeSlider(title: "Width", value: $notchWidthOffset, range: -20...20, signed: true)
                Button("Reset") {
                    notchHeightOffset = 0
                    notchWidthOffset = 0
                }
            } header: {
                Text("Fit to the notch")
            } footer: {
                Text("If the closed island looks taller, shorter, wider or narrower than your notch, nudge it here, point by point.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct SizeSlider: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    let range: ClosedRange<Double>
    var signed = false

    var body: some View {
        LabeledContent(title) {
            HStack {
                Slider(value: $value, in: range, step: 1)
                Text(label)
                    .monospacedDigit()
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }

    private var label: String {
        let points = Int(value)
        return signed && points > 0 ? "+\(points) pt" : "\(points) pt"
    }
}
