nonisolated public enum IslandMode: Hashable, Sendable {
    case idle
    case compact
    /// The pointer just arrived: one more line, or a slight swell when there is nothing to say.
    case peek
    case expanded
}
