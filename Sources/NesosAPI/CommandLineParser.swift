import Foundation

nonisolated public enum CommandLineAction: Equatable, Sendable {
    case help
    case send(APIRequest)
    case ask(APIRequest)
    case hook(CodingAgent)
    case newWidget(name: String, folder: String?)
    case checkWidget(String, arguments: [String])
    case run(command: [String], title: String?, icon: String?, color: APIColor?)
}

nonisolated public enum CommandLineParser {
    public static let usage = """
    Show things in the Nesos island.

    Usage:
      nesos notify <title> [--body <text>] [--url <link>] [--duration <seconds>]
      nesos show <id> <title> [--body <text>] [--url <link>]
      nesos progress <id> <0-100> [title] [--body <text>]
      nesos done <id> [title]
      nesos fail <id> [title]
      nesos dismiss <id>
      nesos clear
      nesos run [--title <text>] -- <command> [arguments]
      nesos ask <question> [--body <details>]
      nesos widget new <name> [--in <folder>]
      nesos widget check <file or name> [action] [text]
      nesos claude-hook, nesos codex-hook
      nesos ping

    Options:
      --icon <name>     an SF Symbol, such as hammer.fill
      --color <name>    \(APIColor.allCases.map(\.rawValue).joined(separator: ", "))

    run shows the command while it works, then whether it succeeded, and exits with its status.
    ask waits for the answer and exits with 0 when allowed, 1 when denied, 2 without an answer.
    widget new starts a script in the folder of Nesos. With --in, it makes a folder ready for the gallery.
    widget check runs a widget as Nesos does, and says what is wrong with what it prints.
    claude-hook and codex-hook are what Claude Code and Codex run, once connected in Settings.
    """

    public static func parse(_ arguments: [String]) throws -> CommandLineAction {
        guard let name = arguments.first, !["help", "--help", "-h"].contains(name) else { return .help }
        var rest = Array(arguments.dropFirst())
        var trailing: [String] = []
        if let separator = rest.firstIndex(of: "--") {
            trailing = Array(rest[(separator + 1)...])
            rest = Array(rest[..<separator])
        }

        var options: [String: String] = [:]
        var words: [String] = []
        var index = 0
        while index < rest.count {
            let word = rest[index]
            if word.hasPrefix("--") {
                let option = String(word.dropFirst(2))
                guard allowedOptions(for: name).contains(option) else { throw APIError("Unknown option for \(name): \(word)") }
                guard index + 1 < rest.count else { throw APIError("\(word) needs a value.") }
                options[option] = rest[index + 1]
                index += 2
            } else {
                words.append(word)
                index += 1
            }
        }

        let color = try options["color"].map { value in
            guard let color = APIColor(rawValue: value) else { throw APIError("Unknown color: \(value)") }
            return color
        }
        if name == "run" {
            guard words.isEmpty, !trailing.isEmpty else { throw APIError("Write the command after --, as in: nesos run -- make test") }
            return .run(command: trailing, title: options["title"], icon: options["icon"], color: color)
        }
        words += trailing

        func text(from start: Int) -> String? {
            words.count > start ? words[start...].joined(separator: " ") : nil
        }
        func exactly(_ count: Int) throws {
            guard words.count <= count else { throw APIError("Too many words for \(name).") }
        }

        var request: APIRequest
        switch name {
        case "ping", "clear":
            try exactly(0)
            request = APIRequest(name == "ping" ? .ping : .clear)
        case "notify":
            request = APIRequest(.notify, title: text(from: 0))
            if let duration = options["duration"] {
                guard let seconds = Double(duration) else { throw APIError("The duration must be a number of seconds.") }
                request.duration = seconds
            }
        case CodingAgent.claude.command, CodingAgent.codex.command:
            try exactly(0)
            return .hook(name == CodingAgent.claude.command ? .claude : .codex)
        case "widget":
            switch words.first {
            case "new":
                guard words.count == 2 else { throw APIError("widget new needs one name, as in: nesos widget new my-widget") }
                return .newWidget(name: words[1], folder: options["in"])
            case "check":
                guard words.count > 1 else { throw APIError("widget check needs a script, as in: nesos widget check my-widget") }
                guard options.isEmpty else { throw APIError("--in is for widget new.") }
                return .checkWidget(words[1], arguments: Array(words.dropFirst(2)))
            default: throw APIError("Write nesos widget new or nesos widget check.")
            }
        case "ask":
            return .ask(try APIRequest(.ask, title: text(from: 0), body: options["body"], icon: options["icon"], color: color).validated())
        case "show":
            request = APIRequest(.show, id: words.first, title: text(from: 1))
        case "progress":
            guard words.count > 1, let percent = Double(words[1].replacingOccurrences(of: "%", with: "")) else {
                throw APIError("progress needs an id and a percentage, as in: nesos progress build 40")
            }
            guard (0...100).contains(percent) else { throw APIError("The percentage must be between 0 and 100.") }
            request = APIRequest(.progress, id: words[0], title: text(from: 2), value: percent / 100)
        case "done", "fail":
            request = APIRequest(.finish, id: words.first, title: text(from: 1), success: name == "done")
        case "dismiss":
            try exactly(1)
            request = APIRequest(.dismiss, id: words.first)
        default:
            throw APIError("Unknown command: \(name). Try: nesos help")
        }
        request.body = options["body"]
        request.icon = options["icon"]
        request.color = color
        request.url = options["url"]
        return .send(try request.validated())
    }

    private static func allowedOptions(for command: String) -> Set<String> {
        switch command {
        case "notify": ["body", "icon", "color", "url", "duration"]
        case "show", "progress", "done", "fail": ["body", "icon", "color", "url"]
        case "ask": ["body", "icon", "color"]
        case "run": ["title", "icon", "color"]
        case "widget": ["in"]
        default: []
        }
    }
}
