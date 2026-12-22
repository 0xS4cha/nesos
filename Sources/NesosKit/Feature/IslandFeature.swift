import SwiftUI

@MainActor
public protocol IslandFeature: AnyObject {
    var descriptor: FeatureDescriptor { get }

    func run(in context: IslandContext) async

    func makeHomeWidget() -> AnyView?

    /// For a feature with several pages. By default, its home widget is the only one.
    func makeHomePages() -> [HomePage]

    func makeSettingsView() -> AnyView?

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
        makeHomeWidget().map { [HomePage(id: descriptor.id, title: descriptor.name, systemImage: descriptor.systemImage, view: $0)] } ?? []
    }
    func makeSettingsView() -> AnyView? { nil }
    func makeDropTargets() -> [DropTarget] { [] }
    var permissions: [Permission] { [] }
    var commands: [FeatureCommand] { [] }
    var isAvailable: Bool { true }
}
