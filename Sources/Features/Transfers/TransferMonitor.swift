import Foundation

nonisolated enum TransferKind: Sendable {
    case downloading
    case receiving
    case copying
}

nonisolated enum TransferEvent: Sendable {
    case started(id: UUID, name: String, url: URL?, kind: TransferKind, fraction: Double, bytes: Int64?)
    case progressed(id: UUID, fraction: Double)
    case ended(id: UUID, completed: Bool)
}

nonisolated enum TransferMonitor {
    static func events(in directory: URL) -> AsyncStream<TransferEvent> {
        AsyncStream { continuation in
            let token = Progress.addSubscriber(forFileURL: directory) { progress in
                let id = UUID()
                let url = progress.userInfo[.fileURLKey] as? URL
                let kind: TransferKind = switch progress.fileOperationKind {
                case .receiving?: .receiving
                case .copying?, .duplicating?: .copying
                default: .downloading
                }
                continuation.yield(.started(
                    id: id,
                    name: url?.lastPathComponent ?? progress.localizedDescription ?? "File",
                    url: url,
                    kind: kind,
                    fraction: progress.fractionCompleted,
                    bytes: progress.kind == .file && progress.totalUnitCount > 0 ? progress.totalUnitCount : nil
                ))
                let observation = progress.observe(\.fractionCompleted) { progress, _ in
                    continuation.yield(.progressed(id: id, fraction: progress.fractionCompleted))
                }
                return {
                    observation.invalidate()
                    continuation.yield(.ended(id: id, completed: progress.fractionCompleted >= 0.999 && !progress.isCancelled))
                }
            }
            let subscription = Subscription(token)
            continuation.onTermination = { _ in subscription.cancel() }
        }
    }

    private final class Subscription: @unchecked Sendable {
        private let token: Any
        init(_ token: Any) { self.token = token }
        func cancel() { Progress.removeSubscriber(token) }
    }
}
