@testable import FeatureAgents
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

struct HookRelayTests {
    @Test func leavesPromptsAndRepliesOut() throws {
        let event = #"{"hook_event_name":"Stop","session_id":"s","cwd":"/a","prompt":"secret","last_assistant_message":"secret","transcript_path":"/t"}"#
        let caller = HookRelay.Caller(ancestors: [12, 7], agent: 12, tty: "ttys001", isScripted: false)
        let message = try #require(HookRelay.message(from: Data(event.utf8), caller: caller))
        #expect(!String(decoding: message, as: UTF8.self).contains("secret"))
        let read = try #require(AgentEvent(message))
        #expect(read.ancestors == [12, 7] && read.pid == 12 && read.tty == "ttys001" && !read.isScripted)
        #expect(HookRelay.message(from: Data("nonsense".utf8), caller: nil) == nil)
    }

    @Test func findsTheProcessesAround() {
        #expect(HookRelay.Caller.current(of: .claude, folder: nil).ancestors.first == getppid())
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
struct AgentModelTests {
    let controller = IslandController()
    let model = AgentModel(.claude)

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
        model.answer(model.questions[0].id, with: .choices(AgentChoice.answered(json, with: [("Which?", ["A", "B"])])))
        let updated = try JSON(parsing: await task.value)["hookSpecificOutput"]?["decision"]?["updatedInput"]
        #expect(updated?["answers"]?["Which?"]?.string == "A, B")
        #expect(updated?["questions"] == json["questions"])
    }

    @Test func ignoresScriptedRuns() async {
        let data = event("PermissionRequest", "s", #","tool_name":"Bash","tool_input":{"command":"ls"},"nesos":{"scripted":true}"#)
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

struct HookConnectionTests {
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
        #expect(HookConnection(.claude, file: url, helper: helper).status == .disconnected)
        try HookConnection(.claude, file: url, helper: helper).connect()
        #expect(HookConnection(.claude, file: url, helper: helper).status == .connected)
        let once = try Data(contentsOf: url)
        try HookConnection(.claude, file: url, helper: helper).connect()
        #expect(try Data(contentsOf: url) == once)
        #expect(try JSON(parsing: once)["hooks"]?["Stop"]?.array?.count == 2)
        #expect(try JSON(parsing: once).members?.map(\.key) == ["theme", "hooks", "model"])
        #expect(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int == 0o600)

        let moved = try self.helper("Moved.app")
        #expect(HookConnection(.claude, file: url, helper: moved).status == .outdated)
        try HookConnection(.claude, file: url, helper: moved).connect()
        #expect(HookConnection(.claude, file: url, helper: moved).status == .connected)

        try HookConnection(.claude, file: url).disconnect()
        #expect(try String(contentsOf: url, encoding: .utf8) == original)
    }

    @Test func neverTouchesAFileItCannotRead() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = try helper()
        for text in ["{ // mine\n}", #"{"hooks":[]}"#, #"{"hooks":{"Stop":{}}}"#, "[]"] {
            try Data(text.utf8).write(to: url)
            #expect(throws: APIError.self) { try HookConnection(.claude, file: url, helper: helper).connect() }
            #expect(try String(contentsOf: url, encoding: .utf8) == text)
        }
    }

    @Test func writesThroughLinks() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = try helper()
        let real = folder.appending(path: "dotfiles.json")
        try Data("{}".utf8).write(to: real)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: real)
        try HookConnection(.claude, file: url, helper: helper).connect()
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: url.path) == real.path)
        #expect(HookConnection(.claude, file: real, helper: helper).status == .connected)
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
        let command = HookConnection(.claude, helper: helper).command
        #expect(HookConnection(.claude, helper: helper).isOurs(command))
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

struct CodingAgentTests {
    @Test func knowsScriptedRuns() {
        let cli = ["CLAUDE_CODE_ENTRYPOINT": "cli"], sdk = ["CLAUDE_CODE_ENTRYPOINT": "sdk-cli"]
        #expect(!CodingAgent.claude.isScripted(arguments: [], environment: cli))
        #expect(CodingAgent.claude.isScripted(arguments: [], environment: sdk))
        #expect(CodingAgent.codex.isScripted(arguments: ["-m", "gpt", "exec", "Fix it"], environment: [:]))
        #expect(CodingAgent.codex.isScripted(arguments: ["e", "Fix it"], environment: [:]))
        #expect(!CodingAgent.codex.isScripted(arguments: ["Fix the exec command"], environment: sdk))
    }

    @Test func readsTheWordsOfACommand() throws {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sleep")
        process.arguments = ["20", "0"]
        try process.run()
        defer { process.terminate() }
        #expect(HookRelay.Caller.arguments(of: process.processIdentifier) == ["20", "0"])
        #expect(HookRelay.Caller.arguments(of: -1).isEmpty)
    }

    /// `script` gives the command a terminal of its own.
    @Test func findsTheWindowOpenOnAFolder() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "nesos-window-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func open() throws -> Process {
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/script")
            process.arguments = ["-q", "/dev/null", "/bin/sleep", "20"]
            process.currentDirectoryURL = folder
            process.standardInput = Pipe()
            process.standardOutput = FileHandle.nullDevice
            try process.run()
            return process
        }
        let path = folder.path(percentEncoded: false)
        #expect(HookRelay.Caller.window(named: "sleep", folder: path) == nil)
        let first = try open()
        defer { first.terminate() }
        var found: Int32?
        for _ in 0..<60 where found == nil {
            try await Task.sleep(for: .milliseconds(50))
            found = HookRelay.Caller.window(named: "sleep", folder: path)
        }
        let window = HookRelay.Caller(around: try #require(found))
        #expect(window.tty?.hasPrefix("ttys") == true && window.ancestors.contains(first.processIdentifier))
        #expect(HookRelay.Caller.window(named: "sleep", folder: "/") == nil)
        // Two windows on the same folder: neither can be told from the other.
        let second = try open()
        defer { second.terminate() }
        for _ in 0..<60 where found != nil {
            try await Task.sleep(for: .milliseconds(50))
            found = HookRelay.Caller.window(named: "sleep", folder: path)
        }
        #expect(found == nil)
    }

    @Test func sendsWhatAToolReceivesOnlyToAsk() throws {
        let event = #"{"hook_event_name":"PostToolUse","session_id":"s","turn_id":"turn","cwd":"/a","tool_name":"Bash","tool_input":{"command":"secret"},"tool_response":"secret"}"#
        let message = try #require(HookRelay.message(from: Data(event.utf8), caller: nil))
        #expect(!String(decoding: message, as: UTF8.self).contains("secret"))
        #expect(AgentEvent(message)?.turn == "turn")
    }

    @Test func showsAPatch() throws {
        let input = #"{"command":"*** Update File: a\n@@\n one\n-two\n+2","description":"Why"}"#
        #expect(ToolDetail.lines(for: "apply_patch", input: try JSON(parsing: Data(input.utf8))) == [
            .init(kind: .plain, text: "*** Update File: a"), .init(kind: .plain, text: "@@"), .init(kind: .plain, text: " one"),
            .init(kind: .removed, text: "two"), .init(kind: .added, text: "2"), .init(kind: .note, text: "description: Why"),
        ])
    }

    @Test func connectsToAFileOfItsOwn() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "nesos-codex-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = folder.appending(path: "Nesos.app/Contents/Helpers/nesos")
        try FileManager.default.createDirectory(at: helper.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh".utf8).write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
        let file = folder.appending(path: "hooks.json")
        let connection = HookConnection(.codex, file: file, helper: helper)
        #expect(connection.status == .disconnected)
        try connection.connect()
        #expect(connection.status == .connected)
        let hooks = try #require(try JSON(parsing: Data(contentsOf: file))["hooks"])
        #expect(hooks["PostToolUse"]?.array?.first?["hooks"]?.array?.first?["async"]?.bool == true)
        #expect(hooks["PermissionRequest"]?.array?.first?["hooks"]?.array?.first?["command"]?.string?.contains("codex-hook") == true)
        #expect(!connection.isOurs("echo " + connection.command))
        let changed = try String(contentsOf: file, encoding: .utf8).replacing("\"async\": true", with: "\"async\": false")
        try Data(changed.utf8).write(to: file)
        #expect(connection.status == .outdated)
        try connection.connect()
        #expect(connection.status == .connected)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: helper.path)
        #expect(connection.status == .outdated)
        #expect(HookConnection(.claude, file: file, helper: helper).status == .disconnected)
        try connection.disconnect()
        #expect(connection.status == .disconnected)
    }
}

/// Codex asks in the terminal only once the hook ends: it must never be kept waiting for nothing.
@MainActor
struct CodexModelTests {
    let controller = IslandController()
    let model = AgentModel(.codex)

    init() { model.context = IslandContext(featureID: "codex", sink: controller) }

    private func event(_ name: String, _ more: String = "") -> Data {
        Data(#"{"hook_event_name":"\#(name)","session_id":"s","cwd":"/a/site"\#(more)}"#.utf8)
    }

    private var question: Data { event("PermissionRequest", #","tool_name":"Bash","tool_input":{"command":"make"}"#) }

    private func ask() async -> Task<Data, Never> {
        let task = Task { await model.receive(question) }
        while model.questions.isEmpty { await Task.yield() }
        return task
    }

    @Test func leavingAQuestionFreesTheTerminal() async {
        _ = await model.receive(event("UserPromptSubmit"))
        let task = await ask()
        model.leave(model.questions[0].id)
        #expect(await task.value.isEmpty)
        #expect(model.questions.isEmpty)
        #expect(model.session("s")?.state == .waiting)
        _ = await model.receive(event("PostToolUse"))
        #expect(model.session("s")?.state == .working)
    }

    @Test func anotherToolDoesNotAnswerForYou() async {
        let task = await ask()
        _ = await model.receive(event("PostToolUse"))
        #expect(model.session("s")?.state == .waiting)
        model.answer(model.questions[0].id, with: .allow)
        #expect(String(decoding: await task.value, as: UTF8.self).contains(#""behavior":"allow""#))
        #expect(model.session("s")?.state == .working)
    }

    @Test func aLockedMacLeavesTheQuestionToTheTerminal() async {
        model.isLocked = { true }
        #expect(await model.receive(question).isEmpty)
        #expect(model.questions.isEmpty)
        #expect(model.session("s")?.state == .waiting)
    }

    @Test func makingRoomInItsMemoryIsNotAPause() async {
        _ = await model.receive(event("UserPromptSubmit"))
        _ = await model.receive(event("SessionStart", #","source":"compact""#))
        #expect(model.session("s")?.state == .working)
        _ = await model.receive(event("SessionStart", #","source":"clear""#))
        #expect(model.session("s")?.state == .idle)
    }

    @Test func lateHooksCannotDisturbAnotherTurn() async {
        let old = #","turn_id":"old""#, current = #","turn_id":"current""#
        _ = await model.receive(event("UserPromptSubmit", old))
        let task = await ask()
        _ = await model.receive(event("UserPromptSubmit", current))
        #expect(model.questions.isEmpty)
        #expect(await task.value.isEmpty)
        let next = await ask()
        model.leave(model.questions[0].id)
        #expect(await next.value.isEmpty)
        for name in ["PostToolUse", "Stop", "Interrupt"] {
            _ = await model.receive(event(name, old))
            #expect(model.session("s")?.state == .waiting)
        }
        _ = await model.receive(event("PostToolUse", current))
        #expect(model.session("s")?.state == .working)
        _ = await model.receive(event("Interrupt", current))
        _ = await model.receive(event("Stop", current))
        #expect(model.session("s")?.state == .idle)
        #expect(controller.entries.isEmpty)
    }

    @Test func resumingReleasesOldApprovalsButCompactingDoesNot() async {
        let task = await ask()
        _ = await model.receive(event("SessionStart", #","source":"compact""#))
        #expect(model.questions.count == 1)
        _ = await model.receive(event("SessionStart", #","source":"resume""#))
        #expect(model.questions.isEmpty && controller.entries.isEmpty)
        #expect(await task.value.isEmpty)
    }

    @Test func latePermissionFallsBackToCodexAndFailureClearsTheCurrentRequest() async {
        _ = await model.receive(event("UserPromptSubmit", #","turn_id":"new""#))
        let stale = event("PermissionRequest", #","turn_id":"old","tool_name":"Bash","tool_input":{"command":"make"}"#)
        #expect(await model.receive(stale).isEmpty)
        #expect(model.questions.isEmpty && model.session("s")?.state == .working)
        let task = await ask()
        _ = await model.receive(event("StopFailure", #","turn_id":"new""#))
        #expect(await task.value.isEmpty)
        #expect(model.questions.isEmpty && model.session("s")?.state == .failed)
    }

    @Test func endingOneThreadDoesNotDismissAnotherQuestion() async {
        let first = await ask()
        let other = Data(#"{"hook_event_name":"UserPromptSubmit","session_id":"other","cwd":"/a/site"}"#.utf8)
        _ = await model.receive(other)
        _ = await model.receive(Data(#"{"hook_event_name":"SessionEnd","session_id":"other"}"#.utf8))
        #expect(model.questions.map(\.session) == ["s"])
        _ = await model.receive(event("SessionEnd"))
        #expect(await first.value.isEmpty)
        #expect(model.sessions.isEmpty && controller.entries.isEmpty)
    }

    @Test func disconnectReleasesPermissionsAndIgnoresCachedHooksUntilReconnect() async {
        let task = await ask()
        model.setConnected(false)
        #expect(await task.value.isEmpty)
        _ = await model.receive(event("UserPromptSubmit"))
        #expect(model.questions.isEmpty && model.sessions.isEmpty && controller.entries.isEmpty)
        model.setConnected(true)
        _ = await model.receive(event("UserPromptSubmit"))
        #expect(model.session("s")?.state == .working)
        _ = await model.receive(event("Stop"))
        #expect(model.session("s")?.state == .done)
        _ = await model.receive(event("UserPromptSubmit"))
        #expect(controller.current?.id.key == "sessions")
    }

    @Test func lockingHandsExistingRequestsBackToCodex() async {
        let task = await ask()
        model.isLocked = { true }
        model.removeDeadSessions()
        #expect(await task.value.isEmpty)
        #expect(model.questions.isEmpty)
        #expect(model.session("s")?.state == .waiting)
    }

    @Test func aFullScreenVideoHandsRequestsBackToCodex() async {
        let task = await ask()
        controller.yieldsToVideo = true
        model.removeDeadSessions()
        #expect(await task.value.isEmpty)
        #expect(await model.receive(question).isEmpty)
        #expect(model.questions.isEmpty)
        #expect(model.session("s")?.state == .waiting)
    }

    @Test func missingCommandIsNotApprovable() async {
        let data = event("PermissionRequest", #","tool_name":"Bash","tool_input":{"description":"no command"}"#)
        #expect(await model.receive(data).isEmpty)
        #expect(model.questions.isEmpty)
        #expect(model.session("s")?.state == .waiting)
    }

    @Test func sameFolderThreadsHaveDistinctLabelsAndOnlyDesktopGetsLinks() async throws {
        let id = "01900000-0000-7000-8000-000000000001"
        for thread in [id, "01900000-0000-7000-8000-000000000002"] {
            _ = await model.receive(Data(#"{"hook_event_name":"SessionStart","session_id":"\#(thread)","cwd":"/a/site"}"#.utf8))
        }
        #expect(Set(model.sessions.map { model.label(for: $0) }).count == 2)
        var session = try #require(model.session(id))
        let app = "com.openai.codex"
        #expect(TerminalFocus.threadURL(for: session, agent: .codex, bundleID: app)?.absoluteString == "codex://threads/\(id)")
        #expect(TerminalFocus.threadURL(for: session, agent: .claude, bundleID: app) == nil)
        #expect(TerminalFocus.threadURL(for: session, agent: .codex, bundleID: "com.apple.Terminal") == nil)
        session.tty = "ttys003"
        #expect(TerminalFocus.threadURL(for: session, agent: .codex, bundleID: app) == nil)
        let invalid = AgentSession(id: "../settings", folder: "site", state: .idle)
        #expect(TerminalFocus.threadURL(for: invalid, agent: .codex, bundleID: app) == nil)
    }

    @Test func ambiguousServerDoesNotKeepAnOldTerminal() async {
        _ = await model.receive(event("SessionStart", #","nesos":{"ancestors":[22,33],"tty":"ttys003"}"#))
        #expect(model.session("s")?.tty == "ttys003")
        _ = await model.receive(event("UserPromptSubmit", #","nesos":{"ancestors":[44]}"#))
        #expect(model.session("s")?.tty == nil)
        #expect(model.session("s")?.ancestors == [44])
    }
}
