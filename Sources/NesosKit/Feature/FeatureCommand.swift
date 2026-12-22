/// One action a keyboard shortcut can run.
public struct FeatureCommand: Identifiable {
    public let id: String
    public let title: String
    public let systemImage: String
    public let perform: () -> Void

    public init(id: String, title: String, systemImage: String, perform: @escaping () -> Void) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.perform = perform
    }
}
