@testable import FeatureGitHub
import Foundation
import Testing

struct GitHubTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func run(
        _ id: Int, _ status: String, _ conclusion: String? = nil, sha: String = "abc", event: String = "push", at offset: Double = 0
    ) -> WorkflowRun {
        WorkflowRun(
            id: id, name: "CI", display_title: "Fix", head_branch: "main", head_sha: sha, status: status, conclusion: conclusion,
            event: event, html_url: URL(string: "https://github.com/a/b/actions/runs/\(id)")!,
            created_at: now + offset, run_started_at: now + offset, updated_at: now + offset + 60
        )
    }

    private func build(_ runs: [WorkflowRun]) -> Build { Build.group(runs, in: "a/b")[0] }

    @Test func oneCommitIsOneBuild() {
        let builds = Build.group([run(1, "completed", "success"), run(2, "in_progress"), run(3, "completed", "success", sha: "def", at: -500)], in: "a/b")
        #expect(builds.map(\.commit) == ["abc", "def"])
        #expect(builds.map(\.state) == [.running, .passed])
        #expect(builds[0].focus?.id == 2)
    }

    @Test func oneFailureFailsTheBuild() {
        let failed = build([run(1, "completed", "success"), run(2, "completed", "failure")])
        #expect(failed.state == .failed)
        #expect(failed.focus?.id == 2)
        #expect(build([run(1, "completed", "skipped"), run(2, "completed", "cancelled")]).state == .passed)
        #expect(build([run(1, "completed", "cancelled")]).state == .stopped)
    }

    @Test func scheduledRunsAreLeftOut() {
        #expect(Build.group([run(1, "in_progress", event: "schedule")], in: "a/b").isEmpty)
    }

    @Test func onlyNewsIsAnnounced() {
        let live = build([run(1, "in_progress")])
        let done = build([run(1, "completed", "success")])
        #expect(GitHubModel.changes(from: [], to: [live], since: now) == [.started(live)])
        #expect(GitHubModel.changes(from: [live], to: [live], since: now).isEmpty)
        #expect(GitHubModel.changes(from: [live], to: [done], since: now) == [.ended(done)])
        #expect(GitHubModel.changes(from: [done], to: [done], since: now).isEmpty)
        #expect(GitHubModel.changes(from: [], to: [done], since: now + 10).isEmpty, "Older than the launch")
        #expect(GitHubModel.changes(from: [], to: [done], since: now - 10) == [.ended(done)], "Faster than a look")
    }

    @Test func quietRepositoriesAreNotRead() {
        let old = GitHubClient.Repository(name: "a/old", pushed: now - 9000)
        let fresh = GitHubClient.Repository(name: "a/fresh", pushed: now - 100)
        let pushed = GitHubClient.Repository(name: "a/pushed", pushed: now - 1000)
        let known = ["a/old": old.pushed, "a/fresh": fresh.pushed, "a/pushed": now - 5000]
        let read = GitHubModel.toRead([fresh, pushed, old], known: known, builds: [], now: now)
        #expect(read.map(\.name) == ["a/fresh", "a/pushed"])
    }

    @Test func theLinkGoesToTheFailedStep() throws {
        let json = """
        [{"name":"lint","conclusion":"success","html_url":"https://github.com/a/b/actions/runs/1/job/1","steps":[]},
         {"name":"test","conclusion":"failure","html_url":"https://github.com/a/b/actions/runs/1/job/2","steps":[
           {"name":"Set up","number":1,"conclusion":"success"},{"name":"Run tests","number":4,"conclusion":"failure"}]}]
        """
        let step = try #require(FailedStep(jobs: GitHubClient.decoder().decode([WorkflowJob].self, from: Data(json.utf8))))
        #expect(step.name == "test › Run tests")
        #expect(step.url.absoluteString == "https://github.com/a/b/actions/runs/1/job/2#step:4:1")
    }
}
