import AppKit
import NesosKit
import SwiftUI

public final class WidgetsFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "widgets",
        name: "Script Widgets",
        systemImage: "curlybraces",
        summary: "Your own pages in the island: a script prints JSON, Nesos draws it.",
        category: .tools,
        tint: .mint
    )

    private static let active = Setting.feature("widgets", "active", default: [String]())
    private static let installed = Setting.feature("widgets", "installed", default: [String: String]())

    private let model: WidgetsModel

    public init() {
        let folder = ProcessInfo.processInfo.environment["NESOS_WIDGETS"].map { URL(filePath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Nesos/Widgets")
        model = WidgetsModel(
            folder: folder, active: Self.active.value, installed: Self.installed.value,
            saveInstalled: { Self.installed.value = $0 }, save: { Self.active.value = $0 }
        )
    }

    public func makeHomePages() -> [HomePage] {
        model.pages.map { script in
            HomePage(
                id: FeatureID("widgets/\(script.id)"),
                title: model.states[script.id]?.content?.title?.text ?? script.name,
                systemImage: descriptor.systemImage,
                view: AnyView(WidgetPage(model: model, script: script))
            )
        }
    }

    public func makeSettingsView() -> AnyView? {
        AnyView(WidgetsSettings(model: model))
    }

    public func run(in context: IslandContext) async {
        while !Task.isCancelled {
            model.scan()
            if !ScreenLock.isLocked { model.tick() }
            try? await Task.sleep(for: .seconds(1))
        }
        model.stop()
    }
}

private struct WidgetsSettings: View {
    let model: WidgetsModel

    @State private var failure: String?
    @State private var showsGallery = false

    var body: some View {
        if model.scripts.isEmpty {
            Text("No script yet. Discover some, or start from the example.")
                .foregroundStyle(.secondary)
        }
        ForEach(model.scripts) { script in
            Toggle(isOn: Binding { model.active.contains(script.id) } set: { model.setActive(script.id, $0) }) {
                Text(verbatim: script.id)
                if !script.isExecutable {
                    Text("Not executable. In Terminal: chmod +x, then this file.")
                } else if let failure = model.states[script.id]?.failure {
                    Text(verbatim: failure.message).foregroundStyle(.red)
                }
            }
            .disabled(!script.isExecutable)
        }
        LabeledContent("From the community") {
            Button("Discover…") { showsGallery = true }
        }
        .sheet(isPresented: $showsGallery) { GalleryView(model: model) { showsGallery = false } }
        LabeledContent {
            Button("Open Folder") { model.openFolder() }
            Button("Add the Example") {
                do {
                    try model.addExample()
                    failure = nil
                } catch {
                    failure = error.localizedDescription
                }
            }
        } label: {
            Text("Scripts")
            if let failure { Text(verbatim: failure).foregroundStyle(.red) }
        }
        LabeledContent("Guide") {
            Link("Keys and examples", destination: URL(string: "https://github.com/0xS4cha/nesos/blob/main/docs/widgets.md")!)
        }
        Text("A script runs under your account, like in Terminal, but without the permissions you gave Nesos. Turn on only the ones you trust.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .task {
                while !Task.isCancelled {
                    model.scan()
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }
}
