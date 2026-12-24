import Darwin
import Foundation
import NesosAPI

func complain(_ message: String) {
    FileHandle.standardError.write(Data("nesos: \(message)\n".utf8))
}

func run(_ command: [String], title: String?, icon: String?, color: APIColor?) -> Int32 {
    let client = APIClient()
    let id = "run-\(getpid())"
    let title = title ?? command.joined(separator: " ")
    var isShown = false
    do {
        try client.send(APIRequest(.show, id: id, title: title, icon: icon ?? "terminal.fill", color: color, pid: getpid()))
        isShown = true
    } catch {
        complain("\(error) Running the command anyway.")
    }

    for signalNumber in [SIGINT, SIGQUIT] { signal(signalNumber) { _ in } }
    var pid = pid_t()
    var arguments: [UnsafeMutablePointer<CChar>?] = command.map { strdup($0) } + [nil]
    let launched = posix_spawnp(&pid, command[0], nil, nil, &arguments, environ)
    arguments.forEach { free($0) }

    var code: Int32
    if launched == 0 {
        var status: Int32 = 0
        while waitpid(pid, &status, 0) < 0, errno == EINTR {}
        let terminatingSignal = status & 0x7F
        code = terminatingSignal == 0 ? (status >> 8) & 0xFF : 128 + terminatingSignal
    } else {
        complain("\(command[0]): \(String(cString: strerror(launched)))")
        code = launched == ENOENT ? 127 : 126
    }
    if isShown {
        _ = try? client.send(APIRequest(.finish, id: id, title: title, body: code == 0 ? nil : "Exit code \(code)", success: code == 0))
    }
    return code
}

/// Always succeeds: the agent must go on, and ask in the terminal, whatever happens here.
func hook(of agent: CodingAgent) -> Never {
    if let message = HookRelay.message(from: FileHandle.standardInput.readDataToEndOfFile(), of: agent),
       let reply = HookRelay.send(message, from: agent), !reply.isEmpty {
        FileHandle.standardOutput.write(reply)
    }
    exit(0)
}

do {
    switch try CommandLineParser.parse(Array(CommandLine.arguments.dropFirst())) {
    case .help:
        print(CommandLineParser.usage)
    case .send(let request):
        try APIClient().send(request)
        if request.command == .ping { print("Nesos is listening.") }
    case .ask(let request):
        do {
            switch try APIClient().send(request).decision {
            case .allow: exit(0)
            case .deny: exit(1)
            case nil: exit(2)
            }
        } catch {
            complain("\(error)")
            exit(2)
        }
    case .newWidget(let name, let folder):
        try createWidget(name, in: folder)
    case .checkWidget(let word, let arguments):
        exit(try checkWidget(word, arguments))
    case .hook(let agent):
        hook(of: agent)
    case .run(let command, let title, let icon, let color):
        exit(run(command, title: title, icon: icon, color: color))
    }
} catch {
    complain("\(error)")
    exit(1)
}
