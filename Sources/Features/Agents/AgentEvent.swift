import Foundation
import NesosAPI
import NesosKit

nonisolated struct AgentEvent: Sendable {
    let name: String
    let session: String
    let turn: String?
    let folder: String
    let notification: String?
    /// Why the session starts: startup, resume, compact…
    let source: String?
    let tool: String?
    let input: JSON
    let suggestions: [JSON]
    let ancestors: [Int32]
    let pid: Int32?
    let tty: String?
    /// Nobody watches a scripted run: it must not wait for an answer.
    let isScripted: Bool

    init?(_ data: Data) {
        guard let json = try? JSON(parsing: data),
              let name = json["hook_event_name"]?.string,
              let session = json["session_id"]?.string, !session.isEmpty
        else { return nil }
        self.name = name
        self.session = session
        turn = json["turn_id"]?.string.flatMap { $0.isEmpty ? nil : $0 }
        let folder = json["cwd"]?.string.map { URL(filePath: $0).lastPathComponent } ?? ""
        self.folder = Invisibles.reveal(String((folder == "/" ? "" : folder).prefix(80)))
        source = json["source"]?.string
        notification = json["notification_type"]?.string
        tool = json["tool_name"]?.string
        input = json["tool_input"] ?? .null
        suggestions = json["permission_suggestions"]?.array ?? []
        let caller = json["nesos"]
        ancestors = (caller?["ancestors"]?.array ?? []).compactMap { $0.integer.flatMap { Int32(exactly: $0) } }.filter { $0 > 1 }
        pid = caller?["agent"]?.integer.flatMap { Int32(exactly: $0) }
        tty = caller?["tty"]?.string
        isScripted = caller?["scripted"]?.bool ?? false
    }
}

nonisolated enum AgentAnswer: Equatable, Sendable {
    case allow
    case alwaysAllow([JSON])
    case choices(JSON)
    case deny

    var output: Data {
        var decision: [JSON.Member] = []
        switch self {
        case .allow:
            decision = [.init("behavior", .string("allow"))]
        case .alwaysAllow(let rules):
            decision = [.init("behavior", .string("allow")), .init("updatedPermissions", .array(rules))]
        case .choices(let input):
            decision = [.init("behavior", .string("allow")), .init("updatedInput", input)]
        case .deny:
            decision = [.init("behavior", .string("deny")), .init("message", .string("The user denied this from the Nesos island."))]
        }
        return JSON.object([.init("hookSpecificOutput", .object([
            .init("hookEventName", .string("PermissionRequest")),
            .init("decision", .object(decision)),
        ]))]).data()
    }
}

/// A rule Claude Code offers to remember.
nonisolated struct PermissionRule: Equatable, Sendable {
    let entry: JSON
    let names: [String]
    let destination: String

    /// Only rules that allow something: a click must never change the permission mode or widen folders.
    init?(_ entry: JSON) {
        guard entry["type"]?.string == "addRules", entry["behavior"]?.string == "allow",
              let destination = entry["destination"]?.string,
              let rules = entry["rules"]?.array, !rules.isEmpty else { return nil }
        let names = rules.compactMap { rule -> String? in
            guard let tool = rule["toolName"]?.string else { return nil }
            return Invisibles.reveal(rule["ruleContent"]?.string.map { "\(tool)(\($0))" } ?? tool)
        }
        guard names.count == rules.count else { return nil }
        self.entry = entry
        self.names = names
        self.destination = destination
    }
}

nonisolated struct AgentChoice: Equatable, Sendable {
    struct Option: Equatable, Sendable {
        let label: String
        let description: String
    }

    let question: String
    let options: [Option]
    let allowsSeveral: Bool

    static func list(in input: JSON) -> [AgentChoice]? {
        guard let questions = input["questions"]?.array, !questions.isEmpty else { return nil }
        let choices = questions.compactMap { item -> AgentChoice? in
            guard let question = item["question"]?.string, let options = item["options"]?.array, !options.isEmpty else { return nil }
            let read = options.compactMap { option in
                option["label"]?.string.map { Option(label: $0, description: option["description"]?.string ?? "") }
            }
            guard read.count == options.count else { return nil }
            return AgentChoice(question: question, options: read, allowsSeveral: item["multiSelect"]?.bool ?? false)
        }
        return choices.count == questions.count ? choices : nil
    }

    static func answered(_ input: JSON, with answers: [(question: String, labels: [String])]) -> JSON {
        var input = input
        input["answers"] = .object(answers.map { .init($0.question, .string($0.labels.joined(separator: ", "))) })
        return input
    }
}

/// What a tool is about to do, line by line. Everything it receives is listed.
nonisolated struct ToolDetail: Equatable, Sendable {
    enum Kind: Sendable { case plain, note, added, removed }

    let kind: Kind
    let text: String

    static let limit = 20_000

    static func lines(for tool: String, input: JSON) -> [ToolDetail]? {
        var rest = input.members ?? []
        var lines: [ToolDetail] = []
        func take(_ key: String) -> String? {
            guard let index = rest.firstIndex(where: { $0.key == key }), let text = rest[index].value.string else { return nil }
            rest.remove(at: index)
            return text
        }
        func add(_ kind: Kind, _ text: String) {
            for line in Invisibles.reveal(text).split(separator: "\n", omittingEmptySubsequences: false) {
                lines.append(ToolDetail(kind: kind, text: String(line)))
            }
        }

        // The patch of Codex, whose lines say themselves what changes.
        if tool == "apply_patch", let patch = take("command") {
            for line in Invisibles.reveal(patch).split(separator: "\n", omittingEmptySubsequences: false) {
                let kind: Kind = line.hasPrefix("+") ? .added : line.hasPrefix("-") ? .removed : .plain
                lines.append(ToolDetail(kind: kind, text: String(kind == .plain ? line : line.dropFirst())))
            }
        }
        for key in ["command", "file_path", "url", "query"] {
            guard let main = take(key) else { continue }
            add(.plain, main)
            break
        }
        var changes: [ToolDetail] = []
        if input["old_string"]?.string != nil, input["new_string"]?.string != nil,
           let old = take("old_string"), let new = take("new_string") {
            changes = difference(from: Invisibles.reveal(old), to: Invisibles.reveal(new))
        } else if tool == "Write", let content = take("content") {
            changes = Invisibles.reveal(content).split(separator: "\n", omittingEmptySubsequences: false)
                .map { ToolDetail(kind: .added, text: String($0)) }
        }
        func note(_ member: JSON.Member) { add(.note, "\(member.key): \(member.value.string ?? member.value.text())") }
        // Options that are off can wait below the change.
        rest.filter { $0.value != .bool(false) }.forEach(note)
        lines += changes
        rest.filter { $0.value == .bool(false) }.forEach(note)
        return lines.reduce(0) { $0 + $1.text.count + 1 } > limit ? nil : lines
    }

    static func difference(from old: String, to new: String) -> [ToolDetail] {
        let before = old.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let after = new.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var removed = Set<Int>()
        var added = Set<Int>()
        for change in after.difference(from: before) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): added.insert(offset)
            }
        }
        var lines: [ToolDetail] = []
        var left = 0
        var right = 0
        while left < before.count || right < after.count {
            if left < before.count, removed.contains(left) {
                lines.append(ToolDetail(kind: .removed, text: before[left])); left += 1
            } else if right < after.count, added.contains(right) {
                lines.append(ToolDetail(kind: .added, text: after[right])); right += 1
            } else {
                lines.append(ToolDetail(kind: .plain, text: before[left])); left += 1; right += 1
            }
        }
        return lines
    }
}
