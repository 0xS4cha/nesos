import AppKit
import NesosKit
import SwiftUI

public final class WidgetsFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "widgets",
        name: "Widgets",
        systemImage: "puzzlepiece.extension.fill",
        summary: "Pages and blocks for the island, made by the community or by you.",
        category: .tools,
        tint: .mint
    )

    private static let active = Setting.feature("widgets", "active", default: [String]())
    private static let installed = Setting.feature("widgets", "installed", default: [String: String]())

    private static let library = Setting.feature("widgets", "library", default: Data())

    private let model: WidgetsModel

    public init() {
        let folder = ProcessInfo.processInfo.environment["NESOS_WIDGETS"].map { URL(filePath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Nesos/Widgets")
        model = WidgetsModel(
            folder: folder, active: Self.active.value, installed: Self.installed.value,
            library: (try? JSONDecoder().decode(WidgetsModel.Library.self, from: Self.library.value)) ?? .init(),
            saveInstalled: { Self.installed.value = $0 },
            saveLibrary: { Self.library.value = (try? JSONEncoder().encode($0)) ?? Data() },
            save: { Self.active.value = $0 }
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

    public func makeHomeTiles() -> [HomeTile] {
        model.pages.map { script in
            HomeTile(
                id: "widgets/\(script.id)", title: model.states[script.id]?.content?.title?.text ?? script.name,
                systemImage: descriptor.systemImage
            ) { [model] size in
                ScriptTile(model: model, script: script, size: size)
            }
        }
    }

    public func makeHub(host: FeatureHost) -> AnyView? {
        AnyView(HubView(model: model, host: host, feature: descriptor.id))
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
