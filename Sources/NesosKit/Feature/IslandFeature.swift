import SwiftUI

@MainActor
public protocol IslandFeature: AnyObject {
    var descriptor: FeatureDescriptor { get }

    func run(in context: IslandContext) async

    func makeHomeWidget() -> AnyView?

    /// What the home widget needs of the open island. Nil takes it all.
    var pageHeight: CGFloat? { get }

    /// True while the home widget has nothing to show: the island skips its page.
    var isPageIdle: Bool { get }

    /// For a feature with several pages. By default, its home widget is the only one.
    func makeHomePages() -> [HomePage]

    /// Blocks for the home page, where the user picks a few and places them.
    func makeHomeTiles() -> [HomeTile]

    /// What to show while the Mac is locked. Anyone can see it: nothing private, unless the user asked for it.
    func makeLockItems() -> [LockItem]

    func makeSettingsView() -> AnyView?

    /// What its settings are called, as written there, for the search of the Settings window.
    var settingsTexts: [LocalizedStringResource] { get }

    /// What to write in a file of settings, as JSON, for a feature that keeps more than plain settings. Nothing secret.
    /// After an import, the feature finds it under `SettingsBackup.pendingKey`.
    var backup: Data? { get }

    /// A page of its own in Settings, listed with those of the island, instead of a switch and a form.
    func makeHub(host: FeatureHost) -> AnyView?

    func makeDropTargets() -> [DropTarget]

    var permissions: [Permission] { get }

    /// What a keyboard shortcut can do with this feature while it is on.
    var commands: [FeatureCommand] { get }

    /// False hides the feature from Settings, when what it works with is not on this Mac.
    var isAvailable: Bool { get }
}

public extension IslandFeature {
    func makeHomeWidget() -> AnyView? { nil }
    func makeHomePages() -> [HomePage] {
        makeHomeWidget().map { [HomePage(id: descriptor.id, title: descriptor.name, systemImage: descriptor.systemImage, view: $0, height: pageHeight, isIdle: isPageIdle)] } ?? []
    }
    var pageHeight: CGFloat? { nil }
    var isPageIdle: Bool { false }
    func makeHomeTiles() -> [HomeTile] { [] }
    func makeLockItems() -> [LockItem] { [] }
    func makeSettingsView() -> AnyView? { nil }
    var settingsTexts: [LocalizedStringResource] { [] }
    var backup: Data? { nil }
    func makeHub(host: FeatureHost) -> AnyView? { nil }
    func makeDropTargets() -> [DropTarget] { [] }
    var permissions: [Permission] { [] }
    var commands: [FeatureCommand] { [] }
    var isAvailable: Bool { true }
}

public extension EnvironmentValues {
    /// For a page that links to its own settings. Nil outside the island.
    @Entry var featureHost: FeatureHost?
}
