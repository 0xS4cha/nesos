@testable import FeatureClaude
import Foundation
@testable import NesosAPI
import NesosKit
import Testing

struct JSONTests {
    @Test func keepsOrderAndNumbers() throws {
        let text = #"{"z":1.50,"a":[true,null,-2e3],"é\n":"\u00e9 \"q\" \ud83d\ude00","n":{}}"#
        let json = try JSON(parsing: Data(text.utf8))
        #expect(json.text() == #"{"z":1.50,"a":[true,null,-2e3],"é\n":"é \"q\" 😀","n":{}}"#)
        #expect(try JSON(parsing: json.data(pretty: true)) == json)
    }

    @Test(arguments: ["", "{", "{\"a\":}", "[1,]", "{\"a\":1,}", "01", "nul", "\"\\", "{} x", "\"a"])
    func refusesMistakes(_ text: String) {
        #expect(throws: APIError.self) { try JSON(parsing: Data(text.utf8)) }
    }

    @Test func refusesEndlessNesting() {
        #expect(throws: APIError.self) { try JSON(parsing: Data(repeating: UInt8(ascii: "["), count: 5000)) }
    }
}

struct ClaudeRelayTests {
    @Test func leavesPromptsAndRepliesOut() throws {
        let event = #"{"hook_event_name":"Stop","session_id":"s","cwd":"/a","prompt":"secret","last_assistant_message":"secret","transcript_path":"/t"}"#
        let caller = ClaudeRelay.Caller(ancestors: [12, 7], claude: 12, tty: "ttys001", entrypoint: "cli")
        let message = try #require(ClaudeRelay.message(from: Data(event.utf8), caller: caller))
        #expect(!String(decoding: message, as: UTF8.self).contains("secret"))
        let read = try #require(ClaudeEvent(message))
        #expect(read.ancestors == [12, 7] && read.pid == 12 && read.tty == "ttys001" && !read.isScripted)
        #expect(ClaudeRelay.message(from: Data("nonsense".utf8), caller: nil) == nil)
    }

    @Test func findsTheProcessesAround() {
        #expect(ClaudeRelay.Caller.current().ancestors.first == getppid())
    }
}

struct ToolDetailTests {
    private func lines(_ tool: String, _ input: String) throws -> [ToolDetail]? {
        ToolDetail.lines(for: tool, input: try JSON(parsing: Data(input.utf8)))
    }

    @Test func showsEverythingTheToolReceives() throws {
        let command = try lines("Bash", #"{"dangerouslyDisableSandbox":true,"command":"make\u202e\nrm x"}"#)
        #expect(command?.map(\.text) == ["make⟨U+202E⟩", "rm x", "dangerouslyDisableSandbox: true"])
        let edit = try lines("Edit", #"{"file_path":"/a","old_string":"one\ntwo","new_string":"one\n2","replace_all":true}"#)
        #expect(edit == [
            .init(kind: .plain, text: "/a"), .init(kind: .note, text: "replace_all: true"),
            .init(kind: .plain, text: "one"), .init(kind: .removed, text: "two"), .init(kind: .added, text: "2"),
        ])
        #expect(try lines("Other", #"{"command":5,"x":{"y":[1]}}"#)?.map(\.text) == ["command: 5", #"x: {"y":[1]}"#])
    }

    @Test func leavesWhatIsTooLongToTheTerminal() throws {
        #expect(try lines("Bash", "{\"command\":\"\(String(repeating: "x", count: ToolDetail.limit + 1))\"}") == nil)
    }

    @Test func aDifferenceRebuildsBothSides() {
        let old = "a\nb\nc\nd", new = "b\nx\nd\ne"
        let lines = ToolDetail.difference(from: old, to: new)
        #expect(lines.filter { $0.kind != .added }.map(\.text).joined(separator: "\n") == old)
        #expect(lines.filter { $0.kind != .removed }.map(\.text).joined(separator: "\n") == new)
    }
}

struct PermissionRuleTests {
    private func rule(_ text: String) throws -> PermissionRule? { PermissionRule(try JSON(parsing: Data(text.utf8))) }

    @Test func onlyRemembersRulesThatAllow() throws {
        let allowed = #"{"type":"addRules","rules":[{"toolName":"Bash","ruleContent":"make test"},{"toolName":"Read"}],"behavior":"allow","destination":"localSettings"}"#
        let read = try #require(try rule(allowed))
        #expect(read.names == ["Bash(make test)", "Read"])
        #expect(read.entry.text() == allowed)
        #expect(try rule(#"{"type":"setMode","mode":"bypassPermissions","destination":"session"}"#) == nil)
        #expect(try rule(#"{"type":"addDirectories","directories":["/"],"destination":"session"}"#) == nil)
        #expect(try rule(#"{"type":"replaceRules","rules":[{"toolName":"Bash"}],"behavior":"allow","destination":"session"}"#) == nil)
        #expect(try rule(#"{"type":"addRules","rules":[{"other":1}],"behavior":"allow","destination":"session"}"#) == nil)
    }
}

@MainActor
struct ClaudeModelTests {
    let controller = IslandController()
    let model = ClaudeModel()

    init() { model.context = IslandContext(featureID: "claude", sink: controller) }

    private func event(_ name: String, _ session: String = "s", _ more: String = "") -> Data {
        Data(#"{"hook_event_name":"\#(name)","session_id":"\#(session)","cwd":"/a/site"\#(more)}"#.utf8)
    }

    private func ask(_ session: String = "s", _ tool: String = "Bash", _ input: String = #"{"command":"make"}"#) async -> Task<Data, Never> {
        let count = model.questions.count
        let data = event("PermissionRequest", session, #","tool_name":"\#(tool)","tool_input":\#(input)"#)
        let task = Task { await model.receive(data) }
        while model.questions.count == count { await Task.yield() }
        return task
    }

    @Test func followsASession() async {
        _ = await model.receive(event("UserPromptSubmit"))
        #expect(model.sessions.map(\.state) == [.working])
        #expect(model.sessions.first?.folder == "site")
        #expect(controller.current?.id == ActivityID(feature: "claude", key: "sessions"))
        _ = await model.receive(event("Stop"))
        #expect(model.sessions.map(\.state) == [.done])
        #expect(controller.current?.activity.priority == .critical)
        _ = await model.receive(event("SessionEnd"))
        #expect(model.sessions.isEmpty)
    }

    @Test func answersOneQuestionAtATime() async {
        let first = await ask()
        let second = await ask("t")
        #expect(controller.isExpanded)
        #expect(controller.entries.keys.filter { $0.key.hasPrefix("question") }.count == 1)
        #expect(controller.current?.activity.showsOnLockScreen == false)
        model.answer(model.questions[0].id, with: .allow)
        #expect(String(decoding: await first.value, as: UTF8.self)
            == #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#)
        #expect(model.session("s")?.state == .working)
        #expect(model.session("t")?.state == .waiting)
        #expect(controller.isExpanded)
        model.answer(model.questions[0].id, with: .deny)
        #expect(String(decoding: await second.value, as: UTF8.self).contains(#""behavior":"deny""#))
        #expect(!controller.isExpanded)
    }

    @Test func aQuestionLeftToTheTerminalEndsThere() async {
        let task = await ask()
        model.leave(model.questions[0].id)
        #expect(model.questions.isEmpty)
        #expect(model.session("s")?.state == .waiting)
        task.cancel()
        #expect(await task.value.isEmpty)
        #expect(model.session("s")?.state == .working)
    }

    @Test func theKeyboardWaitsForTheCard() async throws {
        let task = await ask()
        model.answerFromKeyboard(.allow)
        #expect(model.questions.count == 1)
        model.setVisible(true)
        model.answerFromKeyboard(.allow)
        #expect(model.questions.count == 1)
        for _ in 0..<100 where !model.isAnswerable { try await Task.sleep(for: .milliseconds(50)) }
        #expect(model.isAnswerable)
        model.isLocked = { true }
        model.answerFromKeyboard(.allow)
        #expect(model.questions.count == 1)
        model.isLocked = { false }
        model.answerFromKeyboard(.allow)
        #expect(model.questions.isEmpty)
        model.stop()
        #expect(!(await task.value.isEmpty))
    }

    @Test func answersChoices() async throws {
        let input = #"{"questions":[{"question":"Which?","header":"H","options":[{"label":"A","description":"a"},{"label":"B"}],"multiSelect":true}]}"#
        let task = await ask("s", "AskUserQuestion", input)
        guard case .choices(let choices, let json) = model.questions[0].kind else { Issue.record("no choices"); return }
        #expect(choices[0].allowsSeveral && choices[0].options.map(\.label) == ["A", "B"])
        model.answer(model.questions[0].id, with: .choices(ClaudeChoice.answered(json, with: [("Which?", ["A", "B"])])))
        let updated = try JSON(parsing: await task.value)["hookSpecificOutput"]?["decision"]?["updatedInput"]
        #expect(updated?["answers"]?["Which?"]?.string == "A, B")
        #expect(updated?["questions"] == json["questions"])
    }

    @Test func ignoresScriptedRuns() async {
        let data = event("PermissionRequest", "s", #","tool_name":"Bash","tool_input":{"command":"ls"},"nesos":{"entrypoint":"sdk-cli"}"#)
        #expect(await model.receive(data).isEmpty)
        #expect(model.sessions.isEmpty)
    }

    @Test func stoppingFreesEveryone() async {
        let task = await ask()
        model.stop()
        #expect(await task.value.isEmpty)
        #expect(controller.entries.isEmpty)
    }
}

struct ClaudeConnectionTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "nesos-claude-\(UUID())")
    private var url: URL { folder.appending(path: "settings.json") }

    private func helper(_ name: String = "It's Nesos.app") throws -> URL {
        let url = folder.appending(path: "\(name)/Contents/Helpers/nesos")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\necho \"ran $1\"".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    @Test func connectsAndLeavesTheFileAsItWas() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = try helper()
        let original = """
        {
          "theme": "dark",
          "hooks": {
            "Stop": [
              {
                "hooks": [
                  {
                    "type": "command",
                    "command": "say done"
                  }
                ]
              }
            ]
          },
          "model": "opus"
        }

        """
        try Data(original.utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        #expect(ClaudeConnection.status(at: url, helper: helper) == .disconnected)
        try ClaudeConnection.connect(at: url, helper: helper)
        #expect(ClaudeConnection.status(at: url, helper: helper) == .connected)
        let once = try Data(contentsOf: url)
        try ClaudeConnection.connect(at: url, helper: helper)
        #expect(try Data(contentsOf: url) == once)
        #expect(try JSON(parsing: once)["hooks"]?["Stop"]?.array?.count == 2)
        #expect(try JSON(parsing: once).members?.map(\.key) == ["theme", "hooks", "model"])
        #expect(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int == 0o600)

        let moved = try self.helper("Moved.app")
        #expect(ClaudeConnection.status(at: url, helper: moved) == .outdated)
        try ClaudeConnection.connect(at: url, helper: moved)
        #expect(ClaudeConnection.status(at: url, helper: moved) == .connected)

        try ClaudeConnection.disconnect(at: url)
        #expect(try String(contentsOf: url, encoding: .utf8) == original)
    }

    @Test func neverTouchesAFileItCannotRead() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = try helper()
        for text in ["{ // mine\n}", #"{"hooks":[]}"#, #"{"hooks":{"Stop":{}}}"#, "[]"] {
            try Data(text.utf8).write(to: url)
            #expect(throws: APIError.self) { try ClaudeConnection.connect(at: url, helper: helper) }
            #expect(try String(contentsOf: url, encoding: .utf8) == text)
        }
    }

    @Test func writesThroughLinks() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = try helper()
        let real = folder.appending(path: "dotfiles.json")
        try Data("{}".utf8).write(to: real)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: real)
        try ClaudeConnection.connect(at: url, helper: helper)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: url.path) == real.path)
        #expect(ClaudeConnection.status(at: real, helper: helper) == .connected)
    }

    @Test func theCommandRunsAndForgivesAMissingApp() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = try helper()
        func run(_ command: String) throws -> (String, Int32) {
            let process = Process(), output = Pipe()
            process.executableURL = URL(filePath: "/bin/sh")
            process.arguments = ["-c", command]
            process.standardOutput = output
            try process.run()
            process.waitUntilExit()
            return (String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self), process.terminationStatus)
        }
        let command = ClaudeConnection.command(for: helper)
        #expect(ClaudeConnection.isOurs(command))
        #expect(try run(command) == ("ran claude-hook\n", 0))
        try FileManager.default.removeItem(at: helper)
        #expect(try run(command) == ("", 0))
    }
}

struct TerminalScriptTests {
    @Test func onlyAcceptsATerminalName() {
        #expect(TerminalFocus.script(for: "com.apple.Terminal", tty: "ttys003")?.contains("/dev/ttys003") == true)
        #expect(TerminalFocus.script(for: "com.apple.Terminal", tty: "ttys\" & quit") == nil)
        #expect(TerminalFocus.script(for: "com.example.other", tty: "ttys003") == nil)
    }
}
