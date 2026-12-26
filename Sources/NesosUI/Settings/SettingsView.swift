import NesosKit
import SwiftUI

enum SettingsPane: Hashable {
    case general, appearance, profiles, pages, priority, shortcuts, permissions, about
    case feature(FeatureID)

    init(name: String?) {
        switch name {
        case nil, "", "general": self = .general
        case "appearance": self = .appearance
        case "profiles": self = .profiles
        case "pages": self = .pages
        case "shortcuts": self = .shortcuts
        case "priority": self = .priority
        case "permissions": self = .permissions
        case "about": self = .about
        case let id?: self = .feature(FeatureID(id))
        }
    }
}

public struct SettingsView: View {
    let host: FeatureHost
    let controller: IslandController
    let profiles: ProfileStore
    let shortcuts: ShortcutCenter
    @State private var pane: SettingsPane? = .general
    @State private var search = ""
    @State private var isSearching = false
    @State private var found: FoundSetting?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(host: FeatureHost, controller: IslandController, profiles: ProfileStore, shortcuts: ShortcutCenter) {
        self.init(host: host, controller: controller, profiles: profiles, shortcuts: shortcuts, pane: SettingsPane(name: ProcessInfo.processInfo.environment["NESOS_SETTINGS"]))
    }

    init(host: FeatureHost, controller: IslandController, profiles: ProfileStore, shortcuts: ShortcutCenter, pane: SettingsPane) {
        self.host = host
        self.controller = controller
        self.profiles = profiles
        self.shortcuts = shortcuts
        _pane = State(initialValue: pane)
    }

    public var body: some View {
        NavigationSplitView {
            List(selection: selection) {
                if search.allSatisfy(\.isWhitespace) { sections } else { results }
            }
            .searchable(text: $search, isPresented: $isSearching, placement: .sidebar, prompt: Text("Search"))
            .onSubmit(of: .search) { if let first = hits.first { open(first) } }
            .background {
                Button("Search") { isSearching = true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true)
            }
            .navigationSplitViewColumnWidth(min: 240, ideal: 240, max: 280)
        } detail: {
            ScrollViewReader { proxy in
                ZStack {
                    detail(for: pane ?? .general)
                        .id(pane)
                        .transition(.asymmetric(insertion: .opacity, removal: .identity))
                }
                .environment(\.foundSetting, found)
                .task(id: found) {
                    guard let found else { return }
                    // The page has to be laid out before it can scroll.
                    try? await Task.sleep(for: .milliseconds(150))
                    guard !Task.isCancelled else { return }
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { proxy.scrollTo(found.name, anchor: .center) }
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
            .animation(.easeOut(duration: 0.12), value: pane)
        }
        .frame(width: 820, height: 620)
        .toolbar(removing: .sidebarToggle)
        .onChange(of: host.settingsRequest, initial: true) { _, request in
            guard let request else { return }
            found = nil
            pane = SettingsPane(name: request.feature.rawValue)
            // The widgets still have to find the item. Otherwise the same request must work again later.
            if request.item == nil { host.settingsRequest = nil }
        }
    }

    private var files: SettingsFiles { SettingsFiles(host: host, profiles: profiles) }

    private var hits: [SettingsHit] {
        SettingsSearch.hits(for: search, in: SettingsSearch.entries(host: host, shortcuts: shortcuts))
    }

    /// Choosing a page among the results also shows the setting that was found on it.
    private var selection: Binding<SettingsPane?> {
        Binding { pane } set: { new in
            guard let new else { return }
            if !search.allSatisfy(\.isWhitespace), let hit = hits.first(where: { $0.id == new }) {
                open(hit)
            } else {
                found = nil
                pane = new
            }
        }
    }

    private func open(_ hit: SettingsHit, line: String? = nil) {
        found = (line ?? hit.setting).map { FoundSetting(SettingsSearch.row(of: $0)) }
        pane = hit.id
    }

    @ViewBuilder
    private var results: some View {
        let hits = hits
        if hits.isEmpty {
            Text("Nothing found.").foregroundStyle(.secondary)
        }
        ForEach(hits) { hit in
            VStack(alignment: .leading, spacing: 2) {
                SidebarRow(title: hit.entry.title, systemImage: hit.entry.systemImage, tint: hit.entry.tint, isSelected: pane == hit.id, isOff: hit.entry.isOff)
                ForEach(hit.lines, id: \.self) { line in
                    Button { open(hit, line: line) } label: {
                        Text(verbatim: line).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .padding(.leading, 31)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .tag(hit.id)
        }
    }

    @ViewBuilder
    private var sections: some View {
        Section {
            SidebarRow(title: String(localized: "General"), systemImage: "gearshape.fill", tint: .gray, isSelected: pane == .general)
                .tag(SettingsPane.general)
            SidebarRow(title: String(localized: "Profiles"), systemImage: "person.2.fill", tint: .green, isSelected: pane == .profiles)
                .tag(SettingsPane.profiles)
            SidebarRow(title: String(localized: "Shortcuts"), systemImage: "command", tint: .orange, isSelected: pane == .shortcuts)
                .tag(SettingsPane.shortcuts)
        }
        Section("Island") {
            SidebarRow(title: String(localized: "Appearance"), systemImage: "paintbrush.fill", tint: .blue, isSelected: pane == .appearance)
                .tag(SettingsPane.appearance)
            ForEach(host.listed.filter { $0.makeHub(host: host) != nil }, id: \.descriptor.id) { feature in
                let descriptor = feature.descriptor
                SidebarRow(title: descriptor.name, systemImage: descriptor.systemImage, tint: descriptor.tint,
                           isSelected: pane == .feature(descriptor.id))
                    .tag(SettingsPane.feature(descriptor.id))
            }
            SidebarRow(title: String(localized: "Pages"), systemImage: "rectangle.stack.fill", tint: .pink, isSelected: pane == .pages)
                .tag(SettingsPane.pages)
            SidebarRow(title: String(localized: "Priority"), systemImage: "list.number", tint: .indigo, isSelected: pane == .priority)
                .tag(SettingsPane.priority)
            SidebarRow(title: String(localized: "Permissions"), systemImage: "hand.raised.fill", tint: .teal, isSelected: pane == .permissions)
                .tag(SettingsPane.permissions)
        }
        ForEach(FeatureCategory.allCases, id: \.self) { category in
            let features = host.listed.filter { $0.descriptor.category == category && $0.makeHub(host: host) == nil }
            if !features.isEmpty {
                Section(String(localized: category.title)) {
                    ForEach(features, id: \.descriptor.id) { feature in
                        let descriptor = feature.descriptor
                        SidebarRow(
                            title: descriptor.name,
                            systemImage: descriptor.systemImage,
                            tint: descriptor.tint,
                            isSelected: pane == .feature(descriptor.id),
                            isOff: !host.isEnabled(descriptor.id)
                        )
                        .tag(SettingsPane.feature(descriptor.id))
                    }
                }
            }
        }
        Section {
            SidebarRow(title: String(localized: "About"), systemImage: "info", tint: .gray, isSelected: pane == .about)
                .tag(SettingsPane.about)
        }
    }

    @ViewBuilder
    private func detail(for pane: SettingsPane) -> some View {
        switch pane {
        case .general:
            SettingsPage(title: String(localized: "General"), systemImage: "gearshape.fill", tint: .gray) {
                GeneralSettingsView(controller: controller, files: files)
            }
        case .appearance:
            SettingsPage(title: String(localized: "Appearance"), systemImage: "paintbrush.fill", tint: .blue) {
                AppearanceSettingsView()
            }
        case .profiles:
            SettingsPage(title: String(localized: "Profiles"), systemImage: "person.2.fill", tint: .green,
                         subtitle: String(localized: "Different features and looks for different moments.")) {
                ProfilesView(profiles: profiles, files: files)
            }
        case .shortcuts:
            SettingsPage(title: String(localized: "Shortcuts"), systemImage: "command", tint: .orange,
                         subtitle: String(localized: "Use the island from the keyboard, in any app.")) {
                ShortcutsView(center: shortcuts)
            }
        case .pages:
            SettingsPage(title: String(localized: "Pages"), systemImage: "rectangle.stack.fill", tint: .pink,
                         subtitle: String(localized: "What the open island shows, from left to right.")) {
                PagesView(host: host)
            }
        case .priority:
            SettingsPage(title: String(localized: "Priority"), systemImage: "list.number", tint: .indigo,
                         subtitle: String(localized: "Which live activity wins the notch.")) {
                PriorityView(host: host)
            }
        case .permissions:
            SettingsPage(title: String(localized: "Permissions"), systemImage: "hand.raised.fill", tint: .teal) {
                PermissionsView(host: host)
            }
        case .about:
            AboutView()
        case .feature(let id):
            if let feature = host.features.first(where: { $0.descriptor.id == id }) {
                if let hub = feature.makeHub(host: host) {
                    let descriptor = feature.descriptor
                    SettingsPage(title: descriptor.name, systemImage: descriptor.systemImage, tint: descriptor.tint, subtitle: descriptor.summary) {
                        hub
                    }
                } else {
                    FeatureSettingsPane(host: host, feature: feature)
                }
            }
        }
    }
}

private struct SidebarRow: View {
    let title: String
    let systemImage: String
    let tint: Color
    let isSelected: Bool
    var isOff = false

    var body: some View {
        HStack(spacing: 9) {
            IconTile(systemImage: systemImage, tint: tint, size: 22, isDimmed: isOff)
                .symbolEffect(.bounce, value: isSelected)
            Text(title)
                .lineLimit(1)
                .foregroundStyle(isOff ? .secondary : .primary)
            Spacer(minLength: 0)
            if isOff {
                Text("Off")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .overlay(Capsule().strokeBorder(.tertiary))
                    .transition(.scale(0.6).combined(with: .opacity))
            }
        }
        .padding(.vertical, 2)
        .animation(IslandAnimation.content, value: isOff)
    }
}

struct FeatureSettingsPane: View {
    let host: FeatureHost
    let feature: any IslandFeature

    var body: some View {
        let descriptor = feature.descriptor
        let isOn = host.isEnabled(descriptor.id)
        SettingsPage(title: descriptor.name, systemImage: descriptor.systemImage, tint: descriptor.tint,
                     subtitle: descriptor.summary, isDimmed: !isOn) {
            Form {
                Section {
                    Toggle("Enabled", isOn: Binding {
                        host.isEnabled(descriptor.id)
                    } set: { enabled in
                        withAnimation(IslandAnimation.content) { host.setEnabled(descriptor.id, enabled) }
                    })
                }
                if let settings = feature.makeSettingsView() {
                    Section("Settings") {
                        settings
                    }
                    .disabled(!isOn)
                    .opacity(isOn ? 1 : 0.5)
                }
                if !feature.permissions.isEmpty {
                    Section("Permissions") {
                        ForEach(feature.permissions) { permission in
                            PermissionRow(permission: permission, isGranted: permission.isGranted())
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
    }
}
