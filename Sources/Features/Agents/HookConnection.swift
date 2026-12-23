import Foundation
import NesosAPI

/// Adds Nesos to the hooks of a coding agent, and takes it out again.
nonisolated struct HookConnection {
    enum Status: Equatable {
        case disconnected, outdated, connected, unreadable(String)
    }

    let agent: CodingAgent
    let file: URL
    let helper: URL

    init(_ agent: CodingAgent, file: URL? = nil, helper: URL = Bundle.main.bundleURL.appending(path: "Contents/Helpers/nesos")) {
        self.agent = agent
        self.file = file ?? agent.hooksFile
        self.helper = helper
    }

    /// Does nothing once Nesos is gone, so a deleted app leaves no error behind.
    var command: String {
        let path = "'" + helper.path.replacing("'", with: "'\\''") + "'"
        return "if [ -x \(path) ]; then \(path) \(agent.command); fi"
    }

    func isOurs(_ command: String) -> Bool {
        if agent == .codex {
            return command.hasPrefix("if [ -x '") && command.hasSuffix("/Contents/Helpers/nesos' codex-hook; fi")
        }
        return command.contains("/Contents/Helpers/nesos' \(agent.command)")
    }

    var status: Status {
        do {
            let json = try read(file)
            let installed = agent.hooks.map { hook in
                (json["hooks"]?[hook.event]?.array ?? []).flatMap { group in
                    (group["hooks"]?.array ?? []).filter { isOurs($0["command"]?.string ?? "") }
                }
            }
            if installed.allSatisfy(\.isEmpty) { return .disconnected }
            if agent == .codex, !FileManager.default.isExecutableFile(atPath: helper.path) { return .outdated }
            for (hook, entries) in zip(agent.hooks, installed) {
                guard entries.count == 1, let entry = entries.first, entry["command"]?.string == command else { return .outdated }
                if agent == .codex, entry["type"]?.string != "command" || entry["timeout"]?.integer != hook.timeout
                    || (entry["async"]?.bool ?? false) != hook.isAsync { return .outdated }
            }
            return .connected
        } catch {
            return .unreadable(String(describing: error))
        }
    }

    func connect() throws {
        guard FileManager.default.isExecutableFile(atPath: helper.path) else { throw APIError("The nesos command is missing from the app.") }
        guard !helper.path.contains("/AppTranslocation/") else { throw APIError("Move Nesos to the Applications folder first.") }
        try edit { try adding(to: removing(from: $0)) }
    }

    func disconnect() throws {
        try edit { try removing(from: $0) }
    }

    private func adding(to settings: JSON) throws -> JSON {
        var settings = settings
        var hooks = settings["hooks"] ?? .object([])
        for hook in agent.hooks {
            guard let groups = (hooks[hook.event] ?? .array([])).array else { throw malformed }
            var entry = JSON.object([
                .init("type", .string("command")), .init("command", .string(command)), .init("timeout", .number("\(hook.timeout)")),
            ])
            if hook.isAsync { entry["async"] = .bool(true) }
            hooks[hook.event] = .array(groups + [.object([.init("hooks", .array([entry]))])])
        }
        settings["hooks"] = hooks
        return settings
    }

    private func removing(from settings: JSON) throws -> JSON {
        guard let hooks = settings["hooks"] else { return settings }
        guard let events = hooks.members else { throw malformed }
        var settings = settings
        var kept: [JSON.Member] = []
        for event in events {
            guard let groups = event.value.array else { throw malformed }
            var changed = false
            let remaining = groups.compactMap { group -> JSON? in
                guard let list = group["hooks"]?.array else { return group }
                let others = list.filter { !isOurs($0["command"]?.string ?? "") }
                if others.count == list.count { return group }
                changed = true
                guard !others.isEmpty else { return nil }
                var group = group
                group["hooks"] = .array(others)
                return group
            }
            if !(changed && remaining.isEmpty) { kept.append(.init(event.key, .array(remaining))) }
        }
        settings["hooks"] = kept.isEmpty && !events.isEmpty ? nil : .object(kept)
        return settings
    }

    private var malformed: APIError { APIError("The hooks in \(file.lastPathComponent) are not in the expected form.") }

    private func read(_ url: URL) throws -> JSON {
        guard FileManager.default.fileExists(atPath: url.path) else { return .object([]) }
        let data = try Data(contentsOf: url)
        if data.allSatisfy({ [0x20, 0x09, 0x0A, 0x0D].contains($0) }) { return .object([]) }
        let json = try JSON(parsing: data)
        guard json.members != nil else { throw malformed }
        return json
    }

    private func edit(_ change: (JSON) throws -> JSON) throws {
        let files = FileManager.default
        // The file may be a link into a dotfiles folder: write through it.
        let target = file.resolvingSymlinksInPath()
        let before = try read(target)
        let after = try change(before)
        guard after != before else { return }
        try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        var mode: Any = 0o600
        if files.fileExists(atPath: target.path) {
            mode = try files.attributesOfItem(atPath: target.path)[.posixPermissions] ?? mode
            let backup = target.appendingPathExtension("nesos-backup")
            try Data(contentsOf: target).write(to: backup, options: .atomic)
            try files.setAttributes([.posixPermissions: mode], ofItemAtPath: backup.path)
        }
        try Data((after.text(pretty: true) + "\n").utf8).write(to: target, options: .atomic)
        try files.setAttributes([.posixPermissions: mode], ofItemAtPath: target.path)
    }
}
