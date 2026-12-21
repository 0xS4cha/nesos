import os

@MainActor
public protocol ActivitySink: AnyObject {
    func present(_ activity: IslandActivity, from feature: FeatureID)
    func dismiss(_ id: ActivityID)
    func dismissAll(from feature: FeatureID)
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

    public func dismissAll() {
        sink.dismissAll(from: featureID)
    }
}
