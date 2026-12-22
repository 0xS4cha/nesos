import Darwin
import Foundation
import os

/// Runs a program without lending it the permissions macOS gave to Nesos.
///
/// A child process normally counts as part of the app that started it: a script
/// would get its Full Disk Access or Accessibility. Here the child answers for itself.
nonisolated public enum CommandRunner {
    public struct Output: Sendable, Equatable {
        public let status: Int32
        public let output: Data
        public let errors: String
    }

    public enum Failure: Error, Equatable {
        case cannotStart(String)
        case timedOut
        case tooMuchOutput
    }

    /// Where command line tools live: apps do not get the terminal's PATH.
    public static let toolFolders = ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin", NSHomeDirectory() + "/.local/bin"]

    public static func find(_ tool: String) -> URL? {
        toolFolders.map { URL(filePath: $0).appending(path: tool) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    public static func environment(adding extra: [String: String] = [:]) -> [String: String] {
        var result = ProcessInfo.processInfo.environment
        result["PATH"] = (toolFolders + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":")
        return result.merging(extra) { $1 }
    }

    public static func run(
        _ executable: URL, _ arguments: [String] = [], environment: [String: String] = environment(),
        folder: URL? = nil, timeout: Duration = .seconds(10), maximumOutput: Int = 64 * 1024
    ) async throws -> Output {
        let isCancelled = OSAllocatedUnfairLock(initialState: false)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    continuation.resume(with: Result {
                        try runBlocking(
                            executable.path, [executable.path] + arguments, environment: environment, folder: folder?.path,
                            deadline: .now + timeout, maximumOutput: maximumOutput
                        ) { isCancelled.withLock { $0 } }
                    })
                }
            }
        } onCancel: {
            isCancelled.withLock { $0 = true }
        }
    }

    private typealias Disclaim = @convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32

    private static let disclaim: Disclaim? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_spawnattrs_setdisclaim")
        .map { unsafeBitCast($0, to: Disclaim.self) }

    private static func runBlocking(
        _ path: String, _ arguments: [String], environment: [String: String], folder: String?,
        deadline: ContinuousClock.Instant, maximumOutput: Int, isCancelled: () -> Bool
    ) throws -> Output {
        guard let disclaim else { throw Failure.cannotStart("This version of macOS cannot isolate scripts.") }

        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT))
        posix_spawnattr_setpgroup(&attributes, 0)
        guard disclaim(&attributes, 1) == 0 else { throw Failure.cannotStart("macOS refused to isolate the script.") }

        var outputPipe: [Int32] = [-1, -1], errorPipe: [Int32] = [-1, -1]
        guard pipe(&outputPipe) == 0 else { throw Failure.cannotStart(String(cString: strerror(errno))) }
        guard pipe(&errorPipe) == 0 else {
            outputPipe.forEach { close($0) }
            throw Failure.cannotStart(String(cString: strerror(errno)))
        }
        defer { close(outputPipe[0]); close(errorPipe[0]) }

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, outputPipe[1], 1)
        posix_spawn_file_actions_adddup2(&actions, errorPipe[1], 2)
        if let folder { posix_spawn_file_actions_addchdir_np(&actions, folder) }

        var argv = arguments.map { strdup($0) } + [nil]
        var envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { (argv + envp).forEach { free($0) } }

        var pid: pid_t = 0
        let status = posix_spawn(&pid, path, &actions, &attributes, &argv, &envp)
        close(outputPipe[1])
        close(errorPipe[1])
        guard status == 0 else { throw Failure.cannotStart(String(cString: strerror(status))) }

        var output = Data(), errors = Data()
        do {
            var open = [outputPipe[0], errorPipe[0]]
            while !open.isEmpty {
                if isCancelled() { throw CancellationError() }
                if ContinuousClock.now > deadline { throw Failure.timedOut }
                var polled = open.map { pollfd(fd: $0, events: Int16(POLLIN), revents: 0) }
                guard poll(&polled, nfds_t(polled.count), 100) > 0 else { continue }
                for entry in polled where entry.revents != 0 {
                    var buffer = [UInt8](repeating: 0, count: 16384)
                    let count = read(entry.fd, &buffer, buffer.count)
                    if count < 0, errno == EINTR { continue }
                    if count <= 0 {
                        open.removeAll { $0 == entry.fd }
                    } else if entry.fd == outputPipe[0] {
                        output.append(contentsOf: buffer[..<count])
                        if output.count > maximumOutput { throw Failure.tooMuchOutput }
                    } else if errors.count < 8192 {
                        errors.append(contentsOf: buffer[..<count])
                    }
                }
            }
            var result: Int32 = 0
            while waitpid(pid, &result, WNOHANG) == 0 {
                if isCancelled() { throw CancellationError() }
                if ContinuousClock.now > deadline { throw Failure.timedOut }
                usleep(5000)
            }
            let signal = result & 0x7f
            return Output(
                status: signal == 0 ? (result >> 8) & 0xff : 128 + signal,
                output: output, errors: String(decoding: errors, as: UTF8.self)
            )
        } catch {
            kill(-pid, SIGKILL)
            var result: Int32 = 0
            waitpid(pid, &result, 0)
            throw error
        }
    }
}
