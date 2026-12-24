import Foundation
import NesosSystem

nonisolated enum GitHubFailure: Error, Equatable {
    case notInstalled
    case signedOut
    case unavailable(String)

    /// One repository that this account may not read, such as one behind the sign-in of a company.
    var isRefused: Bool {
        guard case .unavailable(let reason) = self, !reason.contains("rate limit") else { return false }
        return ["HTTP 403", "HTTP 404", "HTTP 451"].contains(where: reason.contains)
    }
}

/// Reads GitHub through the `gh` command, so Nesos never sees the token.
nonisolated struct GitHubClient: Sendable {
    struct Repository: Equatable, Sendable {
        let name: String
        let pushed: Date
    }

    static var tool: URL? {
        ProcessInfo.processInfo.environment["NESOS_GH"].map { URL(filePath: $0) } ?? CommandRunner.find("gh")
    }

    private static let query = """
        {viewer{login repositories(first:20,isArchived:false,orderBy:{field:PUSHED_AT,direction:DESC},\
        affiliations:[OWNER,COLLABORATOR,ORGANIZATION_MEMBER],ownerAffiliations:[OWNER,COLLABORATOR,ORGANIZATION_MEMBER])\
        {nodes{nameWithOwner pushedAt}}}}
        """

    func repositories() async throws(GitHubFailure) -> (login: String, repositories: [Repository]) {
        struct Reply: Decodable {
            struct Payload: Decodable { let viewer: Viewer }
            struct Viewer: Decodable { let login: String; let repositories: Nodes }
            struct Nodes: Decodable { let nodes: [Node] }
            struct Node: Decodable { let nameWithOwner: String; let pushedAt: Date? }
            let data: Payload
        }
        let viewer = try await read(Reply.self, ["api", "graphql", "-f", "query=\(Self.query)"]).data.viewer
        return (viewer.login, viewer.repositories.nodes.compactMap { node in
            node.pushedAt.map { Repository(name: node.nameWithOwner, pushed: $0) }
        })
    }

    func runs(in repository: String, by login: String) async throws(GitHubFailure) -> [WorkflowRun] {
        struct Reply: Decodable { let workflow_runs: [WorkflowRun] }
        return try await read(Reply.self, ["api", "repos/\(repository)/actions/runs?per_page=20&actor=\(login)"]).workflow_runs
    }

    /// The page of the step that failed.
    func failure(of run: WorkflowRun, in repository: String) async throws(GitHubFailure) -> FailedStep? {
        struct Reply: Decodable { let jobs: [WorkflowJob] }
        return FailedStep(jobs: try await read(Reply.self, ["api", "repos/\(repository)/actions/runs/\(run.id)/jobs?per_page=100"]).jobs)
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private func read<Reply: Decodable>(_ type: Reply.Type, _ arguments: [String]) async throws(GitHubFailure) -> Reply {
        guard let tool = Self.tool else { throw .notInstalled }
        let environment = CommandRunner.environment(adding: ["GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1", "NO_COLOR": "1"])
        do {
            let output = try await CommandRunner.run(tool, arguments, environment: environment, timeout: .seconds(20), maximumOutput: 4 << 20)
            // gh exits with 4 when nobody is signed in.
            if output.status == 4 || output.errors.contains("HTTP 401") { throw GitHubFailure.signedOut }
            guard output.status == 0 else {
                throw GitHubFailure.unavailable(output.errors.split(separator: "\n").first.map(String.init) ?? "gh: \(output.status)")
            }
            return try Self.decoder().decode(type, from: output.output)
        } catch let failure as GitHubFailure {
            throw failure
        } catch {
            throw .unavailable(String(describing: error))
        }
    }
}
