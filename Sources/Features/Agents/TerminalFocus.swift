import AppKit
import NesosAPI

/// Brings back the window a session runs in.
enum TerminalFocus {
    static func app(for session: AgentSession) -> NSRunningApplication? {
        session.ancestors.lazy
            .compactMap { NSRunningApplication(processIdentifier: $0) }
            .first { $0.activationPolicy == .regular }
    }

    static func threadURL(for session: AgentSession, agent: CodingAgent, bundleID: String?) -> URL? {
        guard agent == .codex, session.tty == nil, bundleID == "com.openai.codex",
              let id = UUID(uuidString: session.id) else { return nil }
        return URL(string: "codex://threads/\(id.uuidString.lowercased())")
    }

    static func show(_ session: AgentSession, agent: CodingAgent) {
        guard let app = app(for: session), let url = app.bundleURL else { return }
        if let thread = threadURL(for: session, agent: agent, bundleID: app.bundleIdentifier) {
            NSWorkspace.shared.open([thread], withApplicationAt: url, configuration: .init()) { _, error in
                if error != nil {
                    Task { @MainActor in NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
                }
            }
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        guard let tty = session.tty, let script = script(for: app.bundleIdentifier, tty: tty) else { return }
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    static func script(for bundleID: String?, tty: String) -> String? {
        guard tty.wholeMatch(of: /tty[a-z0-9]+/) != nil else { return nil }
        switch bundleID {
        case "com.apple.Terminal":
            return """
            tell application id "com.apple.Terminal"
                repeat with w in windows
                    repeat with t in tabs of w
                        if tty of t is "/dev/\(tty)" then
                            set selected of t to true
                            set index of w to 1
                            return
                        end if
                    end repeat
                end repeat
            end tell
            """
        case "com.googlecode.iterm2":
            return """
            tell application id "com.googlecode.iterm2"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            if tty of s is "/dev/\(tty)" then
                                select w
                                select t
                                select s
                                return
                            end if
                        end repeat
                    end repeat
                end repeat
            end tell
            """
        default:
            return nil
        }
    }
}
