import Foundation
import NesosAPI

/// Adds Nesos to the hooks of Claude Code, and takes it out again.
nonisolated enum ClaudeConnection {
    enum Status: Equatable {
        case disconnected, outdated, connected, unreadable(String)
    }

    static let events: [(name: String, timeout: Int)] = [
        ("SessionStart", 5), ("UserPromptSubmit", 5), ("PermissionRequest", 600), ("Notification", 5),
        ("Stop", 5), ("StopFailure", 5), ("Interrupt", 5), ("SessionEnd", 1),
    ]

    static var folder: URL {
        if let path = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"], !path.isEmpty { return URL(filePath: path) }
        return URL.homeDirectory.appending(path: ".claude")
    }

    static var settings: URL { folder.appending(path: "settings.json") }
    static var helper: URL { Bundle.main.bundleURL.appending(path: "Contents/Helpers/nesos") }

    static var isClaudeInstalled: Bool { FileManager.default.fileExists(atPath: folder.path) }

    /// Does nothing once Nesos is gone, so a deleted app leaves no error behind.
    static func command(for helper: URL) -> String {
        let path = "'" + helper.path.replacing("'", with: "'\\''") + "'"
        return "if [ -x \(path) ]; then \(path) claude-hook; fi"
    }

    static func isOurs(_ command: String) -> Bool {
        command.contains("/Contents/Helpers/nesos' claude-hook")
    }

    static func status(at url: URL = settings, helper: URL = helper) -> Status {
        do {
            let json = try read(url)
            let installed = events.map { event in commands(in: json, event: event.name).filter(isOurs) }
            if installed.allSatisfy(\.isEmpty) { return .disconnected }
            return installed.allSatisfy { $0 == [command(for: helper)] } ? .connected : .outdated
        } catch {
            return .unreadable(String(describing: error))
        }
    }

    static func connect(at url: URL = settings, helper: URL = helper) throws {
        guard FileManager.default.isExecutableFile(atPath: helper.path) else { throw APIError("The nesos command is missing from the app.") }
        guard !helper.path.contains("/AppTranslocation/") else { throw APIError("Move Nesos to the Applications folder first.") }
        try edit(url) { try adding(command(for: helper), to: removing(from: $0)) }
    }

    static func disconnect(at url: URL = settings) throws {
        try edit(url) { try removing(from: $0) }
    }

    static func adding(_ command: String, to settings: JSON) throws -> JSON {
        var settings = settings
        var hooks = settings["hooks"] ?? .object([])
        for event in events {
            guard let groups = (hooks[event.name] ?? .array([])).array else { throw malformed }
            let hook = JSON.object([
                .init("type", .string("command")), .init("command", .string(command)), .init("timeout", .number("\(event.timeout)")),
            ])
            hooks[event.name] = .array(groups + [.object([.init("hooks", .array([hook]))])])
        }
        settings["hooks"] = hooks
        return settings
    }

    static func removing(from settings: JSON) throws -> JSON {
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

    private static var malformed: APIError { APIError("The hooks in settings.json are not in the expected form.") }

    private static func commands(in settings: JSON, event: String) -> [String] {
        (settings["hooks"]?[event]?.array ?? []).flatMap { $0["hooks"]?.array ?? [] }.compactMap { $0["command"]?.string }
    }

    private static func read(_ url: URL) throws -> JSON {
        guard FileManager.default.fileExists(atPath: url.path) else { return .object([]) }
        let data = try Data(contentsOf: url)
        if data.allSatisfy({ [0x20, 0x09, 0x0A, 0x0D].contains($0) }) { return .object([]) }
        let json = try JSON(parsing: data)
        guard json.members != nil else { throw malformed }
        return json
    }

    private static func edit(_ url: URL, _ change: (JSON) throws -> JSON) throws {
        let files = FileManager.default
        // The file may be a link into a dotfiles folder: write through it.
        let target = url.resolvingSymlinksInPath()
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
