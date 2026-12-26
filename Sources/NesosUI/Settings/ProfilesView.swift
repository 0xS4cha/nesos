import AppKit
import NesosKit
import NesosSystem
import SwiftUI

struct ProfilesView: View {
    let profiles: ProfileStore
    let files: SettingsFiles

    @State private var focuses: [FocusMode] = []
    @State private var canReadFocus = FocusMonitor.isReadable

    private static let symbols = [
        "capsule.fill", "briefcase.fill", "house.fill", "play.rectangle.fill", "moon.fill", "gamecontroller.fill",
        "book.fill", "graduationcap.fill", "paintbrush.fill", "terminal.fill", "music.note", "airplane",
    ]

    var body: some View {
        Form {
            Section {
                ForEach(profiles.profiles) { row($0) }
            } footer: {
                Text("Each profile keeps its own features, priority, pages, look, header and level style. Changes made in Settings go to the active one.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                LabeledContent {
                    Menu("Add") {
                        ForEach(ProfileTemplate.allCases, id: \.self) { template in
                            Button(template.name, systemImage: template.symbol) {
                                withAnimation(IslandAnimation.content) { _ = profiles.add(template) }
                            }
                        }
                        Divider()
                        Button("Import…", systemImage: "square.and.arrow.down", action: files.open)
                    }
                    .fixedSize()
                } label: {
                    Text("New profile")
                    Text("Starts as a copy of the active one. Presentation turns off what an audience should not see.")
                }
                .findable("New profile")
                if !canReadFocus {
                    LabeledContent {
                        Button("Open Privacy Settings") { Permission.openPrivacySettings("Privacy_AllFiles") }
                    } label: {
                        Text("Follow the Focus of the Mac")
                        Text("Needs Full Disk Access: macOS keeps the current Focus in a protected file.")
                    }
                    .findable("Follow the Focus of the Mac")
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private func refresh() {
        canReadFocus = FocusMonitor.isReadable
        focuses = FocusMonitor.configured()
    }

    private func row(_ profile: Profile) -> some View {
        let isActive = profile.id == profiles.activeID
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                Menu {
                    ForEach(Self.symbols, id: \.self) { symbol in
                        Button { profiles.update(profile.id) { $0.symbol = symbol } } label: { Image(systemName: symbol) }
                    }
                } label: {
                    IconTile(systemImage: profile.symbol, tint: .green, size: 26, isDimmed: !isActive)
                }
                .buttonStyle(.plain)
                .help("Icon")
                TextField("Name", text: Binding { profile.name } set: { name in
                    profiles.update(profile.id) { $0.name = String(name.prefix(30)) }
                })
                .labelsHidden()
                .textFieldStyle(.plain)
                .fontWeight(isActive ? .semibold : .regular)
                if isActive {
                    Text("Active").font(.callout).foregroundStyle(.green)
                } else {
                    Button("Use") { withAnimation(IslandAnimation.content) { profiles.activate(profile.id) } }
                }
                Button { files.export(profile) } label: { Image(systemName: "square.and.arrow.up") }
                    .buttonStyle(.borderless)
                    .help("Export this profile, to share it")
                Button { withAnimation(IslandAnimation.content) { profiles.remove(profile.id) } } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless)
                    .disabled(profiles.profiles.count < 2)
                    .help("Delete")
            }
            if canReadFocus, profiles.profiles.count > 1 {
                Picker("Turn on with the Focus", selection: Binding { profile.focus } set: { focus in
                    profiles.update(profile.id) { $0.focus = focus }
                }) {
                    Text("None").tag(String?.none)
                    ForEach(focuses, id: \.identifier) { focus in
                        Label { Text(verbatim: focus.name) } icon: { Image(systemName: focus.systemImage) }
                            .tag(Optional(focus.identifier))
                    }
                    if let focus = profile.focus, !focuses.contains(where: { $0.identifier == focus }) {
                        Text(verbatim: focus).tag(Optional(focus))
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
