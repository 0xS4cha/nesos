import NesosKit
import SwiftUI

enum SettingsPane: Hashable {
    case general, appearance, priority, permissions, about
    case feature(FeatureID)

    init(name: String?) {
        switch name {
        case nil, "", "general": self = .general
        case "appearance": self = .appearance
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
    @State private var pane: SettingsPane? = .general

    public init(host: FeatureHost, controller: IslandController) {
        self.init(host: host, controller: controller, pane: SettingsPane(name: ProcessInfo.processInfo.environment["NESOS_SETTINGS"]))
    }

    init(host: FeatureHost, controller: IslandController, pane: SettingsPane) {
        self.host = host
        self.controller = controller
        _pane = State(initialValue: pane)
    }

    public var body: some View {
        NavigationSplitView {
            List(selection: $pane) {
                Section {
                    SidebarRow(title: String(localized: "General"), systemImage: "gearshape.fill", tint: .gray, isSelected: pane == .general)
                        .tag(SettingsPane.general)
                }
                Section("Island") {
                    SidebarRow(title: String(localized: "Appearance"), systemImage: "paintbrush.fill", tint: .blue, isSelected: pane == .appearance)
                        .tag(SettingsPane.appearance)
                    SidebarRow(title: String(localized: "Priority"), systemImage: "list.number", tint: .indigo, isSelected: pane == .priority)
                        .tag(SettingsPane.priority)
                    SidebarRow(title: String(localized: "Permissions"), systemImage: "hand.raised.fill", tint: .teal, isSelected: pane == .permissions)
                        .tag(SettingsPane.permissions)
                }
                ForEach(FeatureCategory.allCases, id: \.self) { category in
                    let features = host.listed.filter { $0.descriptor.category == category }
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
            .navigationSplitViewColumnWidth(min: 240, ideal: 240, max: 280)
        } detail: {
            ZStack {
                detail(for: pane ?? .general)
                    .id(pane)
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
            .animation(.easeOut(duration: 0.12), value: pane)
        }
        .frame(width: 820, height: 620)
        .toolbar(removing: .sidebarToggle)
    }

    @ViewBuilder
    private func detail(for pane: SettingsPane) -> some View {
        switch pane {
        case .general:
            SettingsPage(title: String(localized: "General"), systemImage: "gearshape.fill", tint: .gray) {
                GeneralSettingsView(controller: controller)
            }
        case .appearance:
            SettingsPage(title: String(localized: "Appearance"), systemImage: "paintbrush.fill", tint: .blue) {
                AppearanceSettingsView()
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
                FeatureSettingsPane(host: host, feature: feature)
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
