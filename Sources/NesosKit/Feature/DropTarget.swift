import Foundation
import SwiftUI

public struct DropTarget: Identifiable {
    public let id: String
    public let title: LocalizedStringKey
    public let systemImage: String
    public let tint: Color
    public let perform: ([URL]) -> Void

    public init(id: String, title: LocalizedStringKey, systemImage: String, tint: Color, perform: @escaping ([URL]) -> Void) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.perform = perform
    }
}
