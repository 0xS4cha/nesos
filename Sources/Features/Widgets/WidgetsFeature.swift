import AppKit
import NesosKit
import SwiftUI

public final class WidgetsFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "widgets",
        name: "Widgets",
        systemImage: "puzzlepiece.extension.fill",
        summary: "Pages and blocks for the island and the desktop, made by the community or by you.",
        category: .tools,
        tint: .mint
    )

    private static let active = Setting.feature("widgets", "active", default: [String]())
    private static let installed = Setting.feature("widgets", "installed", default: [String: String]())

    private static let library = Setting.feature("widgets", "library", default: Data())

    private static let desktop = Setting.feature("widgets", "desktop", default: Data())

    private static let pinned = Setting.feature("widgets", "pinned", default: "")

    private static let muted = Setting.feature("widgets", "muted", default: [String]())

    private static let alerts = Setting.feature("widgets", "alerts", default: Data())

    private let model: WidgetsModel
    private let desktop: DesktopWidgets

    public init() {
        let folder = ProcessInfo.processInfo.environment["NESOS_WIDGETS"].map { URL(filePath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Nesos/Widgets")
        model = WidgetsModel(
            folder: folder, active: Self.active.value, pinned: Self.pinned.value.isEmpty ? nil : Self.pinned.value, installed: Self.installed.value,
            library: (try? JSONDecoder().decode(WidgetsModel.Library.self, from: Self.library.value)) ?? .init(),
            desktop: DesktopBoard((try? JSONDecoder().decode([DesktopPlace].self, from: Self.desktop.value)) ?? []) {
                Self.desktop.value = (try? JSONEncoder().encode($0)) ?? Data()
            },
            muted: Self.muted.value, alerts: (try? JSONDecoder().decode([String: AlertMemory].self, from: Self.alerts.value)) ?? [:],
            saveMuted: { Self.muted.value = $0 },
            saveAlerts: { Self.alerts.value = (try? JSONEncoder().encode($0)) ?? Data() },
            savePinned: { Self.pinned.value = $0 ?? "" },
            saveInstalled: { Self.installed.value = $0 },
            saveLibrary: { Self.library.value = (try? JSONEncoder().encode($0)) ?? Data() },
            save: { Self.active.value = $0 }
        )
        desktop = DesktopWidgets(model: model)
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

    public func makeLockItems() -> [LockItem] {
        guard let pin = model.pin else { return [] }
        return [LockItem(id: descriptor.id, rank: .widget, title: pin.title) {
            Image(systemName: pin.icon).font(.system(size: 18, weight: .medium)).foregroundStyle(pin.color.tint)
        } card: { [model] in
            PinCard(pin: pin, content: model.states[pin.file]?.content)
        }]
    }

    public var backup: Data? { model.backup.isEmpty ? nil : try? JSONEncoder().encode(model.backup) }

    /// After an import. Without network, it waits and tries again.
    private func restore() async {
        let key = SettingsBackup.pendingKey(descriptor.id)
        while !Task.isCancelled, let data = UserDefaults.standard.data(forKey: key) {
            let isDone = if let backup = try? JSONDecoder().decode(WidgetsBackup.self, from: data) {
                await model.restore(backup) { [model] widget throws(GalleryFailure) in try await model.gallery.script(of: widget) }
            } else { true }
            if isDone { UserDefaults.standard.removeObject(forKey: key) } else { try? await Task.sleep(for: .seconds(60)) }
        }
    }

    public var settingsTexts: [LocalizedStringResource] { ["Discover", "From the community", "Write your own"] }

    public func makeHub(host: FeatureHost) -> AnyView? {
        AnyView(HubView(model: model, host: host, feature: descriptor.id))
    }

    public func run(in context: IslandContext) async {
        var shown: WidgetPin?
        model.scan()
        model.announce = { alerts, script, content in
            guard let activity = IslandActivity.alerts(alerts, of: script, content: content) else { return }
            context.present(activity)
            Feedback.play(.alert)
        }
        let restoring = Task { await restore() }
        defer { restoring.cancel() }
        desktop.start { context.openSettings(item: $0) }
        while !Task.isCancelled {
            model.scan()
            if !ScreenLock.isLocked { model.tick() }
            desktop.sync()
            let pin = model.pin
            if pin != shown {
                if let pin { context.present(pin.activity) } else { context.dismiss(WidgetPin.key) }
                shown = pin
            }
            try? await Task.sleep(for: .seconds(1))
        }
        model.announce = { _, _, _ in }
        desktop.stop()
        model.stop()
    }
}
