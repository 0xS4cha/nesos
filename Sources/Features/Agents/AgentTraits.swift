import Foundation
import NesosAPI
import SwiftUI

nonisolated extension CodingAgent {
    struct Hook: Sendable {
        let event: String
        let timeout: Int
        /// The agent goes on without waiting for it.
        var isAsync = false
    }

    var name: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        }
    }

    var shortName: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        }
    }

    var symbol: String {
        switch self {
        case .claude: "sparkles"
        case .codex: "chevron.right.square"
        }
    }

    var tint: Color {
        switch self {
        case .claude: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .codex: Color(red: 0.49, green: 0.62, blue: 1)
        }
    }

    /// Where it keeps its settings. Without this folder, it was never opened on this Mac.
    var folder: URL {
        let (variable, name) = self == .claude ? ("CLAUDE_CONFIG_DIR", ".claude") : ("CODEX_HOME", ".codex")
        if let path = ProcessInfo.processInfo.environment[variable], !path.isEmpty { return URL(filePath: path) }
        return URL.homeDirectory.appending(path: name)
    }

    var hooksFile: URL { folder.appending(path: self == .claude ? "settings.json" : "hooks.json") }

    var hooks: [Hook] {
        switch self {
        case .claude: [
            Hook(event: "SessionStart", timeout: 5), Hook(event: "UserPromptSubmit", timeout: 5), Hook(event: "PermissionRequest", timeout: 600),
            Hook(event: "Notification", timeout: 5), Hook(event: "Stop", timeout: 5), Hook(event: "StopFailure", timeout: 5),
            Hook(event: "Interrupt", timeout: 5), Hook(event: "SessionEnd", timeout: 1),
        ]
        case .codex: [
            Hook(event: "SessionStart", timeout: 5), Hook(event: "UserPromptSubmit", timeout: 5), Hook(event: "PermissionRequest", timeout: 70),
            // The only sign that a question was answered in the terminal.
            Hook(event: "PostToolUse", timeout: 5, isAsync: true), Hook(event: "Stop", timeout: 5),
            Hook(event: "Interrupt", timeout: 3), Hook(event: "SessionEnd", timeout: 3),
        ]
        }
    }
}
