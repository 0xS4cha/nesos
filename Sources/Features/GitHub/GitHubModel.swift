import AppKit
import Foundation
import NesosKit

@MainActor
@Observable
final class GitHubModel {
    enum Status: Equatable {
        case off, connecting, connected(String), failed(GitHubFailure)
    }

    enum Change: Equatable {
        case started(Build)
        case ended(Build)
    }

    static let idlePause = Duration.seconds(30)
    static let livePause = Duration.seconds(10)
    static let listed = 12

    var status = Status.off
    private(set) var builds: [Build] = []
    private(set) var steps: [String: FailedStep] = [:]
    @ObservationIgnored var context: IslandContext?
    @ObservationIgnored private let client = GitHubClient()
    @ObservationIgnored private var pushes: [String: Date] = [:]
    @ObservationIgnored private var hidden: Set<String> = []
    @ObservationIgnored private var since = Date.now

    var isLive: Bool { builds.contains { $0.state == .running } }

    func begin() {
        since = .now
        status = .connecting
    }

    func end() {
        status = .off
        builds = []
        steps = [:]
        pushes = [:]
        hidden = []
    }

    func refresh() async {
        do throws(GitHubFailure) {
            let (login, repositories) = try await client.repositories()
            var found = builds
            for repository in Self.toRead(repositories, known: pushes, builds: builds, now: .now) {
                let runs = try await runs(in: repository.name, by: login)
                found.removeAll { $0.repository == repository.name }
                found += Build.group(runs, in: repository.name).prefix(5)
            }
            guard !Task.isCancelled else { return }
            repositories.forEach { pushes[$0.name] = $0.pushed }
            status = .connected(login)
            let old = builds
            builds = Array(found.sorted { $0.started > $1.started }.prefix(Self.listed))
            for change in Self.changes(from: old, to: builds, since: since) { await announce(change) }
        } catch {
            guard !Task.isCancelled else { return }
            status = .failed(error)
        }
    }

    /// One refused repository does not hide the others.
    private func runs(in repository: String, by login: String) async throws(GitHubFailure) -> [WorkflowRun] {
        do {
            return try await client.runs(in: repository, by: login)
        } catch {
            guard error.isRefused else { throw error }
            return []
        }
    }

    /// Only the repositories where something can have changed. A workflow may start
    /// a little after its push, so a recent push is read again for a few minutes.
    nonisolated static func toRead(
        _ repositories: [GitHubClient.Repository], known: [String: Date], builds: [Build], now: Date
    ) -> [GitHubClient.Repository] {
        let live = Set(builds.filter { $0.state == .running }.map(\.repository))
        return Array(repositories.enumerated().filter { index, repository in
            if known.isEmpty { return index < 5 }
            return live.contains(repository.name) || known[repository.name] != repository.pushed
                || now.timeIntervalSince(repository.pushed) < 300
        }.map(\.element).prefix(8))
    }

    nonisolated static func changes(from old: [Build], to new: [Build], since: Date) -> [Change] {
        let before = Dictionary(old.map { ($0.id, $0) }) { first, _ in first }
        return new.compactMap { build in
            let previous = before[build.id]
            switch build.state {
            case .running: return previous == build ? nil : .started(build)
            case .passed, .failed, .stopped:
                if previous?.state == .running { return .ended(build) }
                // Quick enough to start and end between two looks.
                return previous == nil && build.started > since ? .ended(build) : nil
            }
        }
    }

    func open(_ build: Build) {
        guard let url = steps[build.id]?.url ?? build.focus?.html_url else { return }
        NSWorkspace.shared.open(url)
    }

    func hide(_ build: Build) {
        hidden.insert(build.id)
        context?.dismiss(build.id)
    }

    private func announce(_ change: Change) async {
        switch change {
        case .started(let build):
            guard !hidden.contains(build.id) else { return }
            context?.present(.build(build, model: self, lifetime: .persistent))
        case .ended(let build):
            let wasHidden = hidden.remove(build.id) != nil
            if build.state == .failed, let run = build.focus {
                steps[build.id] = try? await client.failure(of: run, in: build.repository)
            }
            guard !Task.isCancelled else { return }
            if build.state == .stopped || (wasHidden && build.state == .passed) {
                context?.dismiss(build.id)
                return
            }
            context?.present(.build(build, model: self, lifetime: .transient(.seconds(build.state == .failed ? 15 : 6))))
            Feedback.play(.alert)
        }
    }
}
