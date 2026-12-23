import Darwin
import Foundation

/// Passes the hook events of a coding agent to the app, which decides everything.
nonisolated public enum HookRelay {
    public static let maximumMessage = 1024 * 1024

    /// The parts of the event the island uses. Prompts and answers stay out.
    static let kept = [
        "hook_event_name", "session_id", "turn_id", "cwd", "source", "notification_type",
    ]
    /// Only for what waits for an answer.
    static let keptToAsk = ["tool_name", "tool_input", "permission_suggestions"]

    public static func message(from data: Data, of agent: CodingAgent) -> Data? {
        message(from: data, caller: .current(of: agent, folder: (try? JSON(parsing: data))?["cwd"]?.string))
    }

    static func message(from data: Data, caller: Caller?) -> Data? {
        guard let event = try? JSON(parsing: data), let name = event["hook_event_name"]?.string else { return nil }
        let keys = name == "PermissionRequest" ? kept + keptToAsk : kept
        var message = JSON.object(keys.compactMap { key in event[key].map { JSON.Member(key, $0) } })
        if let caller {
            message["nesos"] = .object([
                .init("ancestors", .array(caller.ancestors.map { .number("\($0)") })),
                .init("agent", caller.agent.map { .number("\($0)") } ?? .null),
                .init("tty", caller.tty.map { .string($0) } ?? .null),
                .init("scripted", .bool(caller.isScripted)),
            ])
        }
        return message.data()
    }

    public static func send(_ message: Data, from agent: CodingAgent) -> Data? {
        guard message.count < maximumMessage else { return nil }
        return try? SocketClient.exchange(message, path: agent.socketPath, timeout: agent.answerTimeout, maximumReply: maximumMessage)
    }

    /// Where the hook runs: the agent, and the terminal around it.
    public struct Caller: Equatable, Sendable {
        public var ancestors: [Int32]
        public var agent: Int32?
        public var tty: String?
        public var isScripted: Bool

        public init(ancestors: [Int32], agent: Int32?, tty: String?, isScripted: Bool) {
            self.ancestors = ancestors
            self.agent = agent
            self.tty = tty
            self.isScripted = isScripted
        }

        /// The folder is that of the session.
        public static func current(of agent: CodingAgent, folder: String?) -> Caller {
            var caller = Caller(around: getppid())
            caller.isScripted = agent.isScripted(
                arguments: caller.agent.map(arguments) ?? [], environment: ProcessInfo.processInfo.environment
            )
            // Codex often works in a server of its own, which no terminal started. Its window is the one open on the same folder.
            if agent == .codex, !caller.isScripted, caller.tty == nil, let server = caller.agent, caller.ancestors.last == server,
               let folder, let window = window(named: "codex", folder: folder) {
                caller = Caller(around: window)
            }
            return caller
        }

        /// Follows the processes up from this one. The first that is not a shell is the agent.
        init(around start: Int32) {
            self.init(ancestors: [], agent: nil, tty: nil, isScripted: false)
            var pid = start
            while pid > 1, ancestors.count < 32, let info = Self.info(of: pid) {
                ancestors.append(pid)
                if agent == nil, !["sh", "bash", "zsh", "dash", "fish"].contains(Self.name(info)) { agent = pid }
                // Codex can run its server without a terminal, below the window that has one.
                if agent != nil, tty == nil { tty = Self.terminal(info) }
                pid = Int32(bitPattern: info.pbi_ppid)
            }
        }

        /// The process of this name in a terminal and in this folder. Nil when several could be the one.
        static func window(named name: String, folder: String) -> Int32? {
            let size = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
            guard size > 0, let wanted = realPath(folder) else { return nil }
            var pids = [Int32](repeating: 0, count: Int(size) / MemoryLayout<Int32>.size + 32)
            let filled = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(pids.count * MemoryLayout<Int32>.size))
            let found = pids.prefix(max(0, Int(filled)) / MemoryLayout<Int32>.size).filter { pid in
                guard pid > 1, let info = info(of: pid), self.name(info) == name, terminal(info) != nil else { return false }
                return self.folder(of: pid) == wanted
            }
            return found.count == 1 ? found[0] : nil
        }

        private static func info(of pid: Int32) -> proc_bsdinfo? {
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
        }

        private static func name(_ info: proc_bsdinfo) -> String {
            withUnsafeBytes(of: info.pbi_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }

        private static func terminal(_ info: proc_bsdinfo) -> String? {
            guard info.e_tdev != 0, info.e_tdev != UInt32.max, let device = devname(dev_t(bitPattern: info.e_tdev), S_IFCHR) else { return nil }
            return String(cString: device)
        }

        private static func folder(of pid: Int32) -> String? {
            var info = proc_vnodepathinfo()
            let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
            return realPath(withUnsafeBytes(of: info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) })
        }

        private static func realPath(_ path: String) -> String? {
            guard let real = realpath(path, nil) else { return nil }
            defer { free(real) }
            return String(cString: real)
        }

        /// The words after the name of a command that runs: how many, its path, then each of them, ended by a zero.
        static func arguments(of pid: Int32) -> [String] {
            var name = [CTL_KERN, KERN_PROCARGS2, pid]
            var size = 0
            guard sysctl(&name, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
            var bytes = [UInt8](repeating: 0, count: size)
            guard sysctl(&name, 3, &bytes, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
            let count = bytes.withUnsafeBytes { Int($0.loadUnaligned(as: Int32.self)) }
            let words = bytes[MemoryLayout<Int32>.size..<size].drop { $0 != 0 }.drop { $0 == 0 }
            return words.split(separator: 0, maxSplits: max(count, 1), omittingEmptySubsequences: false)
                .prefix(max(count, 0)).dropFirst().map { String(decoding: $0, as: UTF8.self) }
        }
    }
}
