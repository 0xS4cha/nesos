import NesosKit
import SwiftUI

public struct SettingsView: View {
    let host: FeatureHost
    let controller: IslandController

    public init(host: FeatureHost, controller: IslandController) {
        self.host = host
        self.controller = controller
    }

    public var body: some View {
        TabView {
            GeneralSettingsView(controller: controller)
                .tabItem { Label("General", systemImage: "gearshape") }
            AppearanceSettingsView()
                .tabItem { Label("Appearance", systemImage: "paintbrush") }
            FeaturesSettingsView(host: host)
                .tabItem { Label("Features", systemImage: "square.grid.2x2") }
            PriorityView(host: host)
                .tabItem { Label("Priority", systemImage: "list.number") }
            PermissionsView(host: host)
                .tabItem { Label("Permissions", systemImage: "hand.raised") }
            AboutView()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 560, height: 560)
    }
}
