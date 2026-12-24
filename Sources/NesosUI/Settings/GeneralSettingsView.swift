import NesosKit
import ServiceManagement
import SwiftUI

struct GeneralSettingsView: View {
    let controller: IslandController

    @AppStorage(IslandSettings.hoverDelayMilliseconds.key)
    private var hoverDelay = IslandSettings.hoverDelayMilliseconds.defaultValue
    @AppStorage(IslandSettings.opensOnHover.key)
    private var opensOnHover = IslandSettings.opensOnHover.defaultValue
    @AppStorage(IslandSettings.showsMenuBarIcon.key)
    private var showsMenuBarIcon = IslandSettings.showsMenuBarIcon.defaultValue
    @AppStorage(IslandSettings.opensOnLockScreen.key)
    private var opensOnLockScreen = IslandSettings.opensOnLockScreen.defaultValue
    @AppStorage(Feedback.haptics.key) private var haptics = Feedback.haptics.defaultValue
    @AppStorage(Feedback.sounds.key) private var sounds = Feedback.sounds.defaultValue
    @AppStorage(IslandSettings.peeks.key) private var peeks = IslandSettings.peeks.defaultValue
    @AppStorage(IslandSettings.rememberLastPage.key) private var rememberLastPage = IslandSettings.rememberLastPage.defaultValue
    @AppStorage(IslandSettings.hidesInFullScreen.key)
    private var hidesInFullScreen = IslandSettings.hidesInFullScreen.defaultValue
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: launchAtLoginBinding)
                Toggle(isOn: $showsMenuBarIcon) {
                    Text("Show in the menu bar")
                    Text("Hidden, open Nesos again from the Applications folder to reach these settings.")
                }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }
            Section {
                Picker("Open the island", selection: $opensOnHover) {
                    Text("On hover").tag(true)
                    Text("On click").tag(false)
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $peeks) {
                    Text("Peek first")
                    Text("The pointer shows one line, such as the track or the time left. The island opens if it stays, or on click.")
                }
                LabeledContent("Hover delay") {
                    HStack {
                        SteppedSlider(value: $hoverDelay, in: 0...500, step: 20)
                            .disabled(!opensOnHover && !peeks)
                        Text("\(Int(hoverDelay)) ms")
                            .monospacedDigit()
                            .frame(width: 56, alignment: .trailing)
                    }
                }
                Toggle("Remember last page", isOn: $rememberLastPage)
                Toggle(isOn: $hidesInFullScreen) {
                    Text("Hide in full screen")
                    Text("The island goes away while an app is in full screen, with its activities and the volume and brightness levels. It still opens for a shortcut or a question from Claude Code or Codex.")
                }
                Toggle(isOn: $opensOnLockScreen) {
                    Text("Open on the lock screen")
                    Text("Off, the island only shows activities while the Mac is locked: its pages, like the clipboard, stay out of reach.")
                }
            } footer: {
                Text("The hover delay is how long the pointer rests on the island before it answers. Swipe up on the island with two fingers to hide an activity, and down to bring it back.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                Toggle(isOn: $haptics) {
                    Text("Haptic feedback")
                    Text("Felt on the trackpad when the island opens, closes or changes page.")
                }
                Toggle("Sounds", isOn: $sounds)
            }
        }
        .formStyle(.grouped)
        .onChange(of: hoverDelay, initial: true) { _, delay in
            controller.hoverInDelay = .milliseconds(delay)
        }
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding {
            launchAtLogin
        } set: { enabled in
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
                loginError = nil
            } catch {
                loginError = "Only available from Nesos.app: \(error.localizedDescription)"
            }
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
