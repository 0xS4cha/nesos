import Foundation

/// The coding agents Nesos can follow. Both run a hook, a command that receives JSON, when something happens.
nonisolated public enum CodingAgent: String, CaseIterable, Sendable {
    case claude, codex

    /// What the hook runs: `nesos claude-hook`.
    public var command: String { "\(rawValue)-hook" }

    /// Claude Code asks in the terminal at the same time as the hook. Codex asks there once the hook gives up.
    public var asksAfterHook: Bool { self == .codex }

    /// How long the hook waits for an answer from the island, in seconds.
    public var answerTimeout: Int { asksAfterHook ? 60 : 590 }

    public var socketPath: String {
        if let path = ProcessInfo.processInfo.environment["NESOS_\(rawValue.uppercased())_SOCKET"], !path.isEmpty { return path }
        return URL.applicationSupportDirectory.appending(path: "Nesos/\(rawValue).sock").path(percentEncoded: false)
    }

    /// Whether nobody watches this run, as with `claude -p` and `codex exec`.
    func isScripted(arguments: [String], environment: [String: String]) -> Bool {
        switch self {
        case .claude: environment["CLAUDE_CODE_ENTRYPOINT"]?.hasPrefix("sdk") ?? false
        case .codex: arguments.contains("exec") || arguments.first == "e"
        }
    }
}
