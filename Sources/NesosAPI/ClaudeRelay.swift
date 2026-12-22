import Darwin
import Foundation

/// Passes Claude Code hook events to the app, which decides everything.
nonisolated public enum ClaudeRelay {
    public static let maximumMessage = 1024 * 1024
    /// Shorter than the 600 seconds Claude Code gives the hook.
    public static let answerTimeout = 590

    public static var socketPath: String {
        if let path = ProcessInfo.processInfo.environment["NESOS_CLAUDE_SOCKET"], !path.isEmpty { return path }
        return URL.applicationSupportDirectory.appending(path: "Nesos/claude.sock").path(percentEncoded: false)
    }

    /// The parts of the event the island uses. Prompts and answers stay out.
    static let kept = [
        "hook_event_name", "session_id", "cwd", "notification_type", "tool_name", "tool_input", "permission_suggestions",
    ]

    public static func message(from data: Data, caller: Caller?) -> Data? {
        guard let event = try? JSON(parsing: data), event["hook_event_name"]?.string != nil else { return nil }
        var message = JSON.object(kept.compactMap { key in event[key].map { JSON.Member(key, $0) } })
        if let caller {
            message["nesos"] = .object([
                .init("ancestors", .array(caller.ancestors.map { .number("\($0)") })),
                .init("claude", caller.claude.map { .number("\($0)") } ?? .null),
                .init("tty", caller.tty.map { .string($0) } ?? .null),
                .init("entrypoint", caller.entrypoint.map { .string($0) } ?? .null),
            ])
        }
        return message.data()
    }

    public static func send(_ message: Data) -> Data? {
        guard message.count < maximumMessage else { return nil }
        return try? SocketClient.exchange(message, path: socketPath, timeout: answerTimeout, maximumReply: maximumMessage)
    }

    /// Where the hook runs: Claude Code, and the terminal around it.
    public struct Caller: Equatable, Sendable {
        public var ancestors: [Int32]
        public var claude: Int32?
        public var tty: String?
        public var entrypoint: String?

        public init(ancestors: [Int32], claude: Int32?, tty: String?, entrypoint: String?) {
            self.ancestors = ancestors
            self.claude = claude
            self.tty = tty
            self.entrypoint = entrypoint
        }

        public static func current() -> Caller {
            var caller = Caller(
                ancestors: [], claude: nil, tty: nil,
                entrypoint: ProcessInfo.processInfo.environment["CLAUDE_CODE_ENTRYPOINT"]
            )
            var pid = getppid()
            while pid > 1, caller.ancestors.count < 32 {
                var info = proc_bsdinfo()
                let size = Int32(MemoryLayout<proc_bsdinfo>.size)
                guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { break }
                caller.ancestors.append(pid)
                let name = withUnsafeBytes(of: info.pbi_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
                if caller.claude == nil, !["sh", "bash", "zsh", "dash", "fish"].contains(name) {
                    caller.claude = pid
                    if info.e_tdev != 0, info.e_tdev != UInt32.max, let device = devname(dev_t(bitPattern: info.e_tdev), S_IFCHR) {
                        caller.tty = String(cString: device)
                    }
                }
                pid = Int32(bitPattern: info.pbi_ppid)
            }
            return caller
        }
    }
}
