import SwiftUI

@MainActor
public protocol IslandFeature: AnyObject {
    var descriptor: FeatureDescriptor { get }

    func run(in context: IslandContext) async

    func makeHomeWidget() -> AnyView?

    func makeSettingsView() -> AnyView?

    func makeDropTargets() -> [DropTarget]

    var permissions: [Permission] { get }
}

public extension IslandFeature {
    func makeHomeWidget() -> AnyView? { nil }
    func makeSettingsView() -> AnyView? { nil }
    func makeDropTargets() -> [DropTarget] { [] }
    var permissions: [Permission] { [] }
}
