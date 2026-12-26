import AppKit
import NesosKit
import NesosSystem
import SwiftUI

struct ProfilesView: View {
    let profiles: ProfileStore
    let files: SettingsFiles

    @State private var focuses: [FocusMode] = []
    @State private var canReadFocus = FocusMonitor.isReadable
    @State private var opened: Set<String> = []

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
                VStack(alignment: .leading, spacing: 2) {
                    Text("Automatic profiles")
                    Text("With two profiles or more, each can turn on by itself. The display goes first, then the Focus, then the hours. When it is over, the profile you had comes back. One you choose yourself stays until the next change.")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .findable("Automatic profiles")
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
            if profiles.profiles.count > 1 { automation(profile) }
        }
        .padding(.vertical, 2)
    }

    private func automation(_ profile: Profile) -> some View {
        DisclosureGroup(isExpanded: Binding { opened.contains(profile.id) } set: { isOpen in
            withAnimation(IslandAnimation.content) { _ = isOpen ? opened.insert(profile.id).inserted : opened.remove(profile.id) != nil }
        }) {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("At set hours", isOn: Binding { profile.schedule != nil } set: { isOn in
                    withAnimation(IslandAnimation.content) { profiles.update(profile.id) { $0.schedule = isOn ? .office : nil } }
                })
                if let schedule = profile.schedule {
                    ScheduleEditor(schedule: schedule) { new in profiles.update(profile.id) { $0.schedule = new } }
                }
                Toggle("With an external display", isOn: Binding { profile.usesDisplay == true } set: { isOn in
                    profiles.update(profile.id) { $0.usesDisplay = isOn ? true : nil }
                })
                if canReadFocus { focusPicker(profile) }
            }
            .padding(.top, 8)
        } label: {
            HStack {
                Text("Turns on by itself")
                Spacer()
                Text(verbatim: summary(of: profile)).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }

    private func summary(of profile: Profile) -> String {
        var parts: [String] = []
        if profile.usesDisplay == true { parts.append(String(localized: "External display")) }
        if canReadFocus, let focus = profile.focus { parts.append(focuses.first { $0.identifier == focus }?.name ?? focus) }
        if let schedule = profile.schedule { parts.append(ScheduleEditor.summary(of: schedule)) }
        return parts.isEmpty ? String(localized: "Never") : parts.joined(separator: " · ")
    }

    private func focusPicker(_ profile: Profile) -> some View {
        Picker("With the Focus", selection: Binding { profile.focus } set: { focus in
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
    }
}

private struct ScheduleEditor: View {
    let schedule: ProfileSchedule
    let change: (ProfileSchedule) -> Void

    /// From the first day of the week where the user lives.
    private static var week: [Int] { (0..<7).map { ($0 + Calendar.current.firstWeekday - 1) % 7 + 1 } }

    static func summary(of schedule: ProfileSchedule) -> String {
        let names = Calendar.current.shortStandaloneWeekdaySymbols
        let days = week.filter { schedule.days.contains($0) }
        let places = week.indices.filter { schedule.days.contains(week[$0]) }
        let isRow = days.count > 2 && places.last! - places.first! == days.count - 1
        let text = isRow ? "\(names[days.first! - 1]) – \(names[days.last! - 1])" : days.map { names[$0 - 1] }.joined(separator: ", ")
        return "\(text), \(hour(schedule.start)) – \(hour(schedule.end))"
    }

    private static func date(_ minutes: Int) -> Date {
        // A day without a change of clocks.
        Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: minutes / 60, minute: minutes % 60)) ?? .now
    }

    private static func hour(_ minutes: Int) -> String { date(minutes).formatted(date: .omitted, time: .shortened) }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Self.week, id: \.self) { day in
                let isOn = schedule.days.contains(day)
                Button {
                    var new = schedule
                    if isOn { new.days.remove(day) } else { new.days.insert(day) }
                    // The switch above is there to have none.
                    if !new.days.isEmpty { change(new) }
                } label: {
                    Text(verbatim: Calendar.current.veryShortStandaloneWeekdaySymbols[day - 1])
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isOn ? .white : .secondary)
                        .frame(width: 24, height: 24)
                        .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: Calendar.current.standaloneWeekdaySymbols[day - 1]))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        HStack(spacing: 12) {
            time("From", \.start)
            time("To", \.end)
        }
    }

    private func time(_ title: LocalizedStringKey, _ part: WritableKeyPath<ProfileSchedule, Int>) -> some View {
        HStack(spacing: 6) {
            Text(title)
            DatePicker(title, selection: Binding { Self.date(schedule[keyPath: part]) } set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                var new = schedule
                new[keyPath: part] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                change(new)
            }, displayedComponents: .hourAndMinute)
            // In a form, its own label would take the whole width.
            .labelsHidden()
            .fixedSize()
        }
    }
}
