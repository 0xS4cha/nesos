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
                TilePicker(selection: $look, options: [
                    TileOption(IslandLook.minimal.rawValue, "Minimal black") {
                        WallpaperPreview { MiniIsland() }
                    },
                    TileOption(IslandLook.glass.rawValue, "Glass") {
                        WallpaperPreview { MiniIsland(fill: AnyShapeStyle(.ultraThinMaterial), stroke: .white.opacity(0.35)) }
                    },
                    TileOption(IslandLook.classic.rawValue, "Classic") {
                        WallpaperPreview { MiniIsland(stroke: .pink) }
                    },
                ])
                if look == IslandLook.classic.rawValue {
                    Toggle("Outline with the activity's colour", isOn: $showsAccentOutline)
                }
                Picker("Widget style", selection: $widgetStyle) {
                    Text("Follow macOS").tag(WidgetStyle.followSystem.rawValue)
                    Divider()
                    Text("Default").tag(WidgetStyle.standard.rawValue)
                    Text("Dark").tag(WidgetStyle.dark.rawValue)
                    Text("Clear").tag(WidgetStyle.clear.rawValue)
                    Text("Tinted").tag(WidgetStyle.tinted.rawValue)
                }
                .findable("Widget style")
            } header: {
                Text("Look").findable("Look")
            } footer: {
                Text("The widget style is the one in System Settings › Appearance: Clear turns the open island into glass, Tinted colours it with your accent colour.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                TilePicker(selection: $style, options: [
                    TileOption(IslandStyle.automatic.rawValue, "Automatic") {
                        WallpaperPreview {
                            HStack(spacing: 6) {
                                MiniIsland(width: 34, height: 14)
                                MiniIsland(width: 34, height: 12, attached: false).padding(.top, 5)
                            }
                        }
                    },
                    TileOption(IslandStyle.notch.rawValue, "In the notch") {
                        WallpaperPreview { MiniIsland() }
                    },
                    TileOption(IslandStyle.floating.rawValue, "Floating") {
                        WallpaperPreview { MiniIsland(height: 18, attached: false).padding(.top, 7) }
                    },
                ])
                Picker("Display", selection: $display) {
                    Text("Automatic").tag("automatic")
                    Text("With the menu bar").tag("main")
                    ForEach(NSScreen.screens, id: \.self) { screen in
                        if let id = screen.displayID {
                            Text(screen.localizedName).tag(String(id))
                        }
                    }
                }
                .findable("Display")
                Picker("Top-left corner", selection: $headerClock) {
                    Text("Nothing").tag(HeaderClock.hidden.rawValue)
                    Text("Date").tag(HeaderClock.date.rawValue)
                    Text("Time").tag(HeaderClock.time.rawValue)
                    Text("Date and time").tag(HeaderClock.dateAndTime.rawValue)
                }
                .findable("Top-left corner")
            } header: {
                Text("Position").findable("Position")
            } footer: {
                Text("Automatic attaches the island to the notch, and floats it on screens without one.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                TilePicker(selection: $levelStyle, options: [
                    TileOption(LevelStyle.bar.rawValue, "Bar") {
                        LevelPreview { LevelGauge(value: 0.62).frame(width: 30) }
                    },
                    TileOption(LevelStyle.ring.rawValue, "Ring") {
                        LevelPreview { LevelRing(value: 0.62, tint: .white, lineWidth: 2.5).frame(width: 14, height: 14) }
                    },
                    TileOption(LevelStyle.percent.rawValue, "Percentage") {
                        LevelPreview { Text(verbatim: "62%").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white) }
                    },
                ])
            } header: {
                Text("Volume and brightness").findable("Volume and brightness")
            }
            Section {
                SizeSlider(title: "Width", value: $width, range: 420...640)
                SizeSlider(title: "Height", value: $height, range: 150...260)
            } header: {
                Text("Open island size").findable("Open island size")
            }
            Section {
                SizeSlider(title: "Height", value: $notchHeightOffset, range: -4...4, signed: true)
                SizeSlider(title: "Width", value: $notchWidthOffset, range: -20...20, signed: true)
                Button("Reset") {
                    notchHeightOffset = 0
                    notchWidthOffset = 0
                }
            } header: {
                Text("Fit to the notch").findable("Fit to the notch")
            } footer: {
                Text("If the closed island looks taller, shorter, wider or narrower than your notch, nudge it here, point by point.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
    }
}

private struct LevelPreview<Trailing: View>: View {
    @ViewBuilder let trailing: Trailing

    var body: some View {
        WallpaperPreview {
            MiniIsland(width: 96, height: 22)
                .overlay {
                    HStack {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.white)
                        Spacer()
                        trailing
                    }
                    .padding(.horizontal, 10)
                }
        }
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
                SteppedSlider(value: $value, in: range)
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
