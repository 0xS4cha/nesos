import Foundation
import os

nonisolated struct NowPlayingSnapshot: Decodable, Equatable, Sendable {
    var pid: Int32
    var playing: Bool
    var title: String?
    var artist: String?
    var album: String?
    var duration: Double?
    var elapsed: Double?
    var rate: Double?
    var timestamp: Double?
    var artwork: String?
}

nonisolated enum MediaCommand: Int32, Sendable {
    case play = 0
    case pause = 1
    case togglePlayPause = 2
    case nextTrack = 4
    case previousTrack = 5
}

nonisolated struct MediaRemoteBridge: Sendable {
    let library: URL

    private static let libraryName = "libNesosMediaRemoteBridge.dylib"
    private static let logger = Logger(subsystem: "app.nesos", category: "nowplaying")
    private static let loader = """
    use strict; use DynaLoader;
    my $lib = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
    my $sym = DynaLoader::dl_find_symbol($lib, 'nesos_main') or die DynaLoader::dl_error();
    DynaLoader::dl_install_xsub('main::nesos_main', $sym);
    nesos_main();
    """

    static func locate() -> Self? {
        let candidates = [
            Bundle.main.privateFrameworksURL?.appending(path: libraryName),
            Bundle.main.executableURL?.deletingLastPathComponent().appending(path: libraryName),
        ]
        return candidates.compactMap(\.self)
            .first { FileManager.default.fileExists(atPath: $0.path) }
            .map(Self.init)
    }

    func snapshots() -> AsyncStream<NowPlayingSnapshot> {
        AsyncStream { continuation in
            let task = Task.detached {
                while !Task.isCancelled {
                    await readOnce(into: continuation)
                    try? await Task.sleep(for: .seconds(2))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func send(_ command: MediaCommand) {
        launch(makeProcess(mode: "send", extra: ["NESOS_COMMAND": String(command.rawValue)]))
    }

    /// Plays or pauses, and gives the state the player ends up in. Nil when it could not be read.
    func setPlaying(_ playing: Bool) async -> NowPlayingSnapshot? {
        let output = Pipe()
        let process = ProcessHandle(makeProcess(mode: "playing", extra: ["NESOS_PLAYING": playing ? "1" : "0"], output: output))
        do {
            try process.run()
        } catch {
            Self.logger.error("Could not run the MediaRemote helper: \(error)")
            return nil
        }
        return await withTaskCancellationHandler {
            var last: NowPlayingSnapshot?
            do {
                for try await line in output.fileHandleForReading.bytes.lines {
                    last = (try? JSONDecoder().decode(NowPlayingSnapshot.self, from: Data(line.utf8))) ?? last
                }
            } catch {
                Self.logger.error("MediaRemote helper output failed: \(error)")
            }
            return last
        } onCancel: {
            process.terminate()
        }
    }

    func seek(to seconds: Double) {
        launch(makeProcess(mode: "seek", extra: ["NESOS_POSITION": String(seconds)]))
    }

    private func readOnce(into continuation: AsyncStream<NowPlayingSnapshot>.Continuation) async {
        let output = Pipe()
        let process = ProcessHandle(makeProcess(mode: "stream", output: output))
        do {
            try process.run()
        } catch {
            Self.logger.error("Could not start the MediaRemote helper: \(error)")
            return
        }

        await withTaskCancellationHandler {
            let decoder = JSONDecoder()
            do {
                for try await line in output.fileHandleForReading.bytes.lines {
                    guard let snapshot = try? decoder.decode(NowPlayingSnapshot.self, from: Data(line.utf8)) else { continue }
                    continuation.yield(snapshot)
                }
            } catch {
                Self.logger.error("MediaRemote helper output failed: \(error)")
            }
        } onCancel: {
            process.terminate()
        }
        process.terminate()
    }

    private func launch(_ process: Process) {
        do {
            try process.run()
        } catch {
            Self.logger.error("Could not run the MediaRemote helper: \(error)")
        }
    }

    private func makeProcess(mode: String, extra: [String: String] = [:], output: Pipe? = nil) -> Process {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/perl")
        process.arguments = ["-e", Self.loader, library.path]
        process.environment = extra.merging(["NESOS_MODE": mode]) { $1 }
        process.standardOutput = output ?? FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return process
    }
}

private nonisolated final class ProcessHandle: @unchecked Sendable {
    private let process: Process
    init(_ process: Process) { self.process = process }
    func run() throws { try process.run() }
    func terminate() { if process.isRunning { process.terminate() } }
}
