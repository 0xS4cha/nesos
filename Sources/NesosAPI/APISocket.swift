import Darwin
import Foundation

nonisolated public enum APISocket {
    public static let maximumMessage = 64 * 1024

    public static var defaultPath: String {
        if let path = ProcessInfo.processInfo.environment["NESOS_SOCKET"], !path.isEmpty { return path }
        return URL.applicationSupportDirectory.appending(path: "Nesos/nesos.sock").path(percentEncoded: false)
    }

    static func withAddress<T>(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) throws -> T {
        var address = sockaddr_un()
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { throw APIError("The socket path is too long: \(path)") }
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    static func hasHungUp(_ descriptor: Int32) -> Bool {
        var byte: UInt8 = 0
        return recv(descriptor, &byte, 1, MSG_PEEK | MSG_DONTWAIT) == 0
    }

    static func prepare(_ descriptor: Int32) {
        var on: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var timeout = timeval(tv_sec: 3, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(descriptor, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
    }

    static func connect(to path: String) throws -> Int32? {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        prepare(descriptor)
        let status = try withAddress(path) { Darwin.connect(descriptor, $0, $1) }
        guard status == 0 else {
            close(descriptor)
            return nil
        }
        return descriptor
    }

    static func readLine(from descriptor: Int32, maximum: Int = maximumMessage) -> Data? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16384)
        while data.count <= maximum {
            let count = read(descriptor, &buffer, buffer.count)
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { return nil }
            if let end = buffer[..<count].firstIndex(of: 0x0A) {
                data.append(contentsOf: buffer[..<end])
                return data.count <= maximum ? data : nil
            }
            data.append(contentsOf: buffer[..<count])
        }
        return nil
    }

    @discardableResult
    static func write(_ data: Data, to descriptor: Int32) -> Bool {
        let bytes = [UInt8](data) + [0x0A]
        var offset = 0
        while offset < bytes.count {
            let count = bytes[offset...].withUnsafeBytes { Darwin.write(descriptor, $0.baseAddress, $0.count) }
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { return false }
            offset += count
        }
        return true
    }
}

nonisolated enum SocketClient {
    static func exchange(
        _ message: Data, path: String, timeout: Int? = nil, maximumReply: Int = APISocket.maximumMessage
    ) throws -> Data {
        guard let descriptor = try APISocket.connect(to: path) else {
            throw APIError("Nesos isn't listening. Open Nesos and turn on Settings › Local API.")
        }
        defer { close(descriptor) }
        if let timeout {
            var limit = timeval(tv_sec: timeout, tv_usec: 0)
            setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
        }
        guard APISocket.write(message, to: descriptor),
              let reply = APISocket.readLine(from: descriptor, maximum: maximumReply)
        else { throw APIError("Nesos did not answer.") }
        return reply
    }
}

nonisolated public struct APIClient: Sendable {
    public let path: String

    public init(path: String = APISocket.defaultPath) { self.path = path }

    public static let answerTimeout = 590

    @discardableResult
    public func send(_ request: APIRequest) throws -> APIResponse {
        let reply = try SocketClient.exchange(
            try JSONEncoder().encode(request), path: path, timeout: request.command == .ask ? Self.answerTimeout : nil
        )
        guard let response = try? JSONDecoder().decode(APIResponse.self, from: reply) else { throw APIError("Nesos did not answer.") }
        if !response.ok { throw APIError(response.error ?? "Nesos refused the request.") }
        return response
    }
}

nonisolated public final class APIServer: Sendable {
    private let server: SocketServer

    public init(path: String = APISocket.defaultPath, handler: @escaping @Sendable (APIRequest) async -> APIResponse) throws {
        server = try SocketServer(path: path) { line in
            (try? JSONDecoder().decode(APIRequest.self, from: line))?.command == .ask
        } handler: { line in
            let response: APIResponse
            do {
                response = await handler(try JSONDecoder().decode(APIRequest.self, from: line).validated())
            } catch let error as APIError {
                response = APIResponse(error: error.description)
            } catch {
                response = APIResponse(error: "The request is not valid JSON for this API.")
            }
            return (try? JSONEncoder().encode(response)) ?? Data()
        }
    }

    public func stop() { server.stop() }
}

/// Answers one line per connection, from programs of the same user only.
nonisolated public final class SocketServer: @unchecked Sendable {
    public typealias Handler = @Sendable (Data) async -> Data

    private let path: String
    private let descriptor: Int32
    private let source: any DispatchSourceRead
    private let inode: ino_t

    /// `isQuestion` marks the messages whose handler is cancelled when the caller hangs up.
    public init(
        path: String, maximumMessage: Int = APISocket.maximumMessage,
        isQuestion: @escaping @Sendable (Data) -> Bool, handler: @escaping Handler
    ) throws {
        let folder = URL(filePath: path).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var info = stat()
        if lstat(path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFSOCK else { throw APIError("\(path) is not a socket.") }
            if let other = try APISocket.connect(to: path) {
                close(other)
                throw APIError("Another copy of Nesos is already listening.")
            }
            unlink(path)
        }

        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw APIError("Could not create the socket.") }
        APISocket.prepare(descriptor)
        _ = fcntl(descriptor, F_SETFL, O_NONBLOCK)
        let bound = try APISocket.withAddress(path) { bind(descriptor, $0, $1) }
        guard bound == 0, chmod(path, 0o600) == 0, listen(descriptor, 16) == 0, lstat(path, &info) == 0 else {
            let reason = String(cString: strerror(errno))
            close(descriptor)
            throw APIError("Could not listen on \(path): \(reason)")
        }
        self.path = path
        self.descriptor = descriptor
        self.inode = info.st_ino

        source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: DispatchQueue(label: "app.nesos.api"))
        source.setEventHandler {
            while true {
                let client = accept(descriptor, nil, nil)
                guard client >= 0 else { return }
                _ = fcntl(client, F_SETFL, 0)
                APISocket.prepare(client)
                DispatchQueue.global(qos: .userInitiated).async { Self.serve(client, maximumMessage, isQuestion, handler) }
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
    }

    public func stop() {
        var info = stat()
        if lstat(path, &info) == 0, info.st_ino == inode { unlink(path) }
        source.cancel()
    }

    private static func serve(
        _ client: Int32, _ maximum: Int, _ isQuestion: @Sendable (Data) -> Bool, _ handler: @escaping Handler
    ) {
        var user = uid_t()
        var group = gid_t()
        guard getpeereid(client, &user, &group) == 0, user == getuid(),
              let line = APISocket.readLine(from: client, maximum: maximum)
        else {
            close(client)
            return
        }
        let watches = isQuestion(line)
        Task.detached {
            let answer = Task { await handler(line) }
            let watch = watches ? Task {
                while !Task.isCancelled {
                    try await Task.sleep(for: .milliseconds(300))
                    if APISocket.hasHungUp(client) { return answer.cancel() }
                }
            } : nil
            let response = await answer.value
            watch?.cancel()
            _ = await watch?.result
            APISocket.write(response, to: client)
            close(client)
        }
    }
}
