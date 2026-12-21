import Foundation

nonisolated public struct FeatureDescriptor: Hashable, Sendable {
    public let id: FeatureID
    public let name: String
    public let systemImage: String
    public let summary: String

    public init(id: FeatureID, name: LocalizedStringResource, systemImage: String, summary: LocalizedStringResource = "") {
        self.id = id
        self.name = String(localized: name)
        self.systemImage = systemImage
        self.summary = String(localized: summary)
    }
}
