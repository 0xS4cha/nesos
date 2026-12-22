import Foundation
import SwiftUI

nonisolated public enum FeatureCategory: String, CaseIterable, Hashable, Sendable {
    case media, communication, system, files, tools, time, other

    public var title: LocalizedStringResource {
        switch self {
        case .media: "Media"
        case .communication: "Communication"
        case .system: "System"
        case .files: "Files"
        case .tools: "Tools"
        case .time: "Calendar and Time"
        case .other: "Nesos"
        }
    }
}

nonisolated public struct FeatureDescriptor: Hashable, Sendable {
    public let id: FeatureID
    public let name: String
    public let systemImage: String
    public let summary: String
    public let category: FeatureCategory
    public let tint: Color
    public let isEnabledByDefault: Bool

    public init(
        id: FeatureID,
        name: LocalizedStringResource,
        systemImage: String,
        summary: LocalizedStringResource = "",
        category: FeatureCategory = .other,
        tint: Color = .gray,
        enabledByDefault: Bool = false
    ) {
        self.id = id
        self.name = String(localized: name)
        self.systemImage = systemImage
        self.summary = String(localized: summary)
        self.category = category
        self.tint = tint
        self.isEnabledByDefault = enabledByDefault
    }
}
