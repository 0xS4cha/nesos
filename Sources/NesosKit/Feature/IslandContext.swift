import os

@MainActor
public protocol ActivitySink: AnyObject {
    func present(_ activity: IslandActivity, from feature: FeatureID)
    func dismiss(_ id: ActivityID)
    func dismissAll(from feature: FeatureID)
    func expand(on id: ActivityID)
    func collapseIfIdle()
    var isConcealed: Bool { get }
    var companion: Companion { get }
}

@MainActor
public struct IslandContext {
    public let featureID: FeatureID
    public let logger: Logger
    private let sink: any ActivitySink
    private let settings: (FeatureID, String?) -> Void

    public init(featureID: FeatureID, sink: any ActivitySink, settings: @escaping (FeatureID, String?) -> Void = { _, _ in }) {
        self.settings = settings
        self.featureID = featureID
        self.sink = sink
        self.logger = Logger(subsystem: "app.nesos", category: featureID.rawValue)
    }

    public func present(_ activity: IslandActivity) {
        sink.present(activity, from: featureID)
    }

    public func dismiss(_ key: String) {
        sink.dismiss(ActivityID(feature: featureID, key: key))
    }

    /// Opens the island on one of this feature's activities.
    public func expand(on key: String) {
        sink.expand(on: ActivityID(feature: featureID, key: key))
    }

    /// Closes the island unless the pointer is on it.
    public func collapseIfIdle() {
        sink.collapseIfIdle()
    }

    /// A video has the whole screen: what this feature presents is not seen, and cannot open.
    public var isConcealed: Bool { sink.isConcealed }

    /// Opens this feature in Settings, on one of its items if it has some.
    public func openSettings(item: String? = nil) { settings(featureID, item) }

    /// Opens Settings on another page: a feature, or one of the app such as "profiles".
    public func openSettings(page: FeatureID) { settings(page, nil) }

    public var companion: Companion { sink.companion }

    public func dismissAll() {
        sink.dismissAll(from: featureID)
    }
}
