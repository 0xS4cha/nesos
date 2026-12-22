import os

@MainActor
public protocol ActivitySink: AnyObject {
    func present(_ activity: IslandActivity, from feature: FeatureID)
    func dismiss(_ id: ActivityID)
    func dismissAll(from feature: FeatureID)
    func expand(on id: ActivityID)
    func collapseIfIdle()
    var companion: Companion { get }
}

@MainActor
public struct IslandContext {
    public let featureID: FeatureID
    public let logger: Logger
    private let sink: any ActivitySink

    public init(featureID: FeatureID, sink: any ActivitySink) {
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

    public var companion: Companion { sink.companion }

    public func dismissAll() {
        sink.dismissAll(from: featureID)
    }
}
