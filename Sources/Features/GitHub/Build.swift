import Foundation

nonisolated struct WorkflowRun: Decodable, Equatable, Sendable {
    let id: Int
    let name: String?
    let display_title: String?
    let head_branch: String?
    let head_sha: String
    let status: String
    let conclusion: String?
    let event: String
    let html_url: URL
    let created_at: Date
    let run_started_at: Date?
    let updated_at: Date

    var isDone: Bool { status == "completed" }
    var isFailed: Bool { ["failure", "timed_out", "startup_failure"].contains(conclusion ?? "") }
    var isStopped: Bool { ["cancelled", "action_required", "stale"].contains(conclusion ?? "") }
}

nonisolated struct WorkflowJob: Decodable, Sendable {
    struct Step: Decodable, Sendable {
        let name: String
        let number: Int
        let conclusion: String?
    }

    let name: String
    let conclusion: String?
    let html_url: URL?
    let steps: [Step]?
}

nonisolated struct FailedStep: Equatable, Sendable {
    let name: String
    let url: URL

    init?(jobs: [WorkflowJob]) {
        let failed = ["failure", "timed_out"]
        guard let job = jobs.first(where: { failed.contains($0.conclusion ?? "") }), let page = job.html_url else { return nil }
        if let step = job.steps?.first(where: { failed.contains($0.conclusion ?? "") }) {
            name = "\(job.name) › \(step.name)"
            url = URL(string: "\(page.absoluteString)#step:\(step.number):1") ?? page
        } else {
            name = job.name
            url = page
        }
    }
}

/// Every workflow that one commit started in one repository.
nonisolated struct Build: Identifiable, Equatable, Sendable {
    enum State: Sendable { case running, passed, failed, stopped }

    let repository: String
    let commit: String
    let runs: [WorkflowRun]

    var id: String { "\(repository)@\(commit)" }
    var name: String { repository.split(separator: "/").last.map(String.init) ?? repository }
    var title: String { runs.first?.display_title ?? String(commit.prefix(7)) }
    var branch: String? { runs.first?.head_branch }
    var started: Date { runs.map { $0.run_started_at ?? $0.created_at }.min() ?? .distantPast }
    var ended: Date { runs.map(\.updated_at).max() ?? started }
    var duration: TimeInterval { max(ended.timeIntervalSince(started), 0) }

    var state: State {
        if !runs.allSatisfy(\.isDone) { return .running }
        if runs.contains(where: \.isFailed) { return .failed }
        return runs.allSatisfy(\.isStopped) ? .stopped : .passed
    }

    /// The run to open: the one that failed, or else the one still going.
    var focus: WorkflowRun? {
        runs.first(where: \.isFailed) ?? runs.first { !$0.isDone } ?? runs.first
    }

    /// Scheduled runs belong to nobody's push, even though GitHub names the last committer.
    static func group(_ runs: [WorkflowRun], in repository: String) -> [Build] {
        let mine = runs.filter { !["schedule", "dynamic"].contains($0.event) }
        return Dictionary(grouping: mine, by: \.head_sha)
            .map { Build(repository: repository, commit: $0, runs: $1.sorted { ($0.created_at, $0.id) > ($1.created_at, $1.id) }) }
            .sorted { $0.started > $1.started }
    }
}
