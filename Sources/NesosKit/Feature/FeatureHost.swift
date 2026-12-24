import Foundation
import Observation
import SwiftUI

public struct HomePage: Identifiable {
    public let id: FeatureID
    public let title: String
    public let systemImage: String
    public let view: AnyView
    /// What the page needs of the island. Nil takes it all.
    public let height: CGFloat?
    /// Nothing to show for now: the island skips the page, and Settings still lists it.
    public let isIdle: Bool

    public init(id: FeatureID, title: String, systemImage: String, view: AnyView, height: CGFloat? = nil, isIdle: Bool = false) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.view = view
        self.height = height
        self.isIdle = isIdle
    }
}

@MainActor
@Observable
public final class FeatureHost {
    public let features: [any IslandFeature]
    public private(set) var running: Set<FeatureID> = []
    public private(set) var disabled: Set<FeatureID>
    public private(set) var enabled: Set<FeatureID>

    @ObservationIgnored private let sink: any ActivitySink
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var tasks: [FeatureID: Task<Void, Never>] = [:]
    /// Those turned off, which may still be putting their things away.
    @ObservationIgnored private var ending: [FeatureID: Task<Void, Never>] = [:]

    /// What to show in Settings, asked from the island.
    public struct SettingsRequest: Equatable, Sendable {
        public let feature: FeatureID
        public let item: String?
        /// Asked by a link, which knows the item by its public name.
        public var isFromLink = false
    }

    public var settingsRequest: SettingsRequest?
    /// Brings the Settings window to the front.
    @ObservationIgnored public var showSettings: () -> Void = {}

    private static let disabledKey = "host.disabledFeatures"
    private static let enabledKey = "host.enabledFeatures"

    public init(sink: any ActivitySink, features: [any IslandFeature], defaults: UserDefaults = .standard) {
        let ids = features.map(\.descriptor.id)
        precondition(Set(ids).count == ids.count, "Two features share an id: \(ids)")
        self.sink = sink
        self.features = features
        self.defaults = defaults
        self.disabled = Set((defaults.stringArray(forKey: Self.disabledKey) ?? []).map { FeatureID($0) })
        self.enabled = Set((defaults.stringArray(forKey: Self.enabledKey) ?? []).map { FeatureID($0) })
    }

    /// The features to list in Settings.
    public var listed: [any IslandFeature] {
        features.filter { $0.isAvailable || enabled.contains($0.descriptor.id) }
    }

    public func isEnabled(_ id: FeatureID) -> Bool {
        if enabled.contains(id) { return true }
        if disabled.contains(id) { return false }
        return feature(id)?.descriptor.isEnabledByDefault ?? false
    }

    public func setEnabled(_ id: FeatureID, _ enabled: Bool) {
        if enabled {
            disabled.remove(id)
            self.enabled.insert(id)
            start(id)
        } else {
            disabled.insert(id)
            self.enabled.remove(id)
            stop(id)
        }
        save()
    }

    /// Replaces every choice at once, and starts or stops only what changes.
    public func apply(enabled: Set<FeatureID>, disabled: Set<FeatureID>) {
        self.enabled = enabled
        self.disabled = disabled
        save()
        for id in features.map(\.descriptor.id) {
            if isEnabled(id) { start(id) } else { stop(id) }
        }
    }

    private func save() {
        defaults.set(disabled.map(\.rawValue).sorted(), forKey: Self.disabledKey)
        defaults.set(enabled.map(\.rawValue).sorted(), forKey: Self.enabledKey)
    }

    public var commands: [FeatureCommand] {
        features
            .filter { running.contains($0.descriptor.id) }
            .flatMap(\.commands)
    }

    public func startEnabled() {
        for feature in features where isEnabled(feature.descriptor.id) {
            start(feature.descriptor.id)
        }
    }

    public func stopAll() {
        features.forEach { stop($0.descriptor.id) }
    }

    public func start(_ id: FeatureID) {
        guard tasks[id] == nil, let feature = feature(id) else { return }
        let context = IslandContext(featureID: id, sink: sink) { [weak self] in self?.openSettings(of: id, item: $0) }
        let previous = ending.removeValue(forKey: id)
        tasks[id] = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            await feature.run(in: context)
        }
        running.insert(id)
    }

    public func stop(_ id: FeatureID) {
        guard let task = tasks.removeValue(forKey: id) else { return }
        task.cancel()
        ending[id] = task
        sink.dismissAll(from: id)
        running.remove(id)
    }

    public var homePages: [HomePage] {
        features
            .filter { running.contains($0.descriptor.id) }
            .flatMap { $0.makeHomePages() }
    }

    public var homeTiles: [HomeTile] {
        features
            .filter { running.contains($0.descriptor.id) }
            .flatMap { $0.makeHomeTiles() }
    }

    public var lockItems: [LockItem] {
        features
            .filter { running.contains($0.descriptor.id) }
            .flatMap { $0.makeLockItems() }
            .sorted { $0.rank.rawValue < $1.rank.rawValue }
    }

    /// The blocks that can be on the home page.
    public var availableTiles: Set<String> { Set(homeTiles.map(\.id)) }

    public func openSettings(of feature: FeatureID, item: String? = nil) {
        settingsRequest = SettingsRequest(feature: feature, item: item)
        showSettings()
    }

    public func open(_ link: NesosLink) {
        switch link {
        case .widget(let id): settingsRequest = SettingsRequest(feature: "widgets", item: id, isFromLink: true)
        }
        showSettings()
    }

    public var dropTargets: [DropTarget] {
        features
            .filter { running.contains($0.descriptor.id) }
            .flatMap { $0.makeDropTargets() }
    }

    public var permissions: [Permission] {
        var seen = Set<String>()
        return features
            .filter { isEnabled($0.descriptor.id) }
            .flatMap(\.permissions)
            .filter { seen.insert($0.id).inserted }
            .sorted { ($0.id == "accessibility" ? 0 : 1) < ($1.id == "accessibility" ? 0 : 1) }
    }

    public func descriptor(for id: FeatureID) -> FeatureDescriptor? {
        feature(id)?.descriptor
    }

    private func feature(_ id: FeatureID) -> (any IslandFeature)? {
        features.first { $0.descriptor.id == id }
    }
}
