@testable import FeatureLocalAPI
import Foundation
import NesosAPI
import NesosKit
import Testing

struct CommandLineTests {
    @Test func readsCommands() throws {
        #expect(try CommandLineParser.parse(["notify", "Build", "done", "--icon", "hammer.fill", "--color", "green"])
            == .send(APIRequest(.notify, title: "Build done", icon: "hammer.fill", color: .green)))
        #expect(try CommandLineParser.parse(["progress", "build", "40%", "Compiling"])
            == .send(APIRequest(.progress, id: "build", title: "Compiling", value: 0.4)))
        #expect(try CommandLineParser.parse(["fail", "build"]) == .send(APIRequest(.finish, id: "build", success: false)))
        #expect(try CommandLineParser.parse(["run", "--title", "Tests", "--", "make", "--color", "test"])
            == .run(command: ["make", "--color", "test"], title: "Tests", icon: nil, color: nil))
        #expect(try CommandLineParser.parse([]) == .help)
    }

    @Test(arguments: [
        ["notify"], ["progress", "build"], ["progress", "build", "140"], ["progress", "build", "nan"], ["show", "build"],
        ["notify", "x", "--color", "beige"], ["notify", "x", "--icon"], ["notify", "x", "--url", "file:///etc/passwd"],
        ["notify", "x", "--duration", "900"], ["run", "make"], ["launch"], ["dismiss", "a", "b"], ["clear", "--icon", "x"],
    ])
    func refusesMistakes(_ arguments: [String]) {
        #expect(throws: APIError.self) { try CommandLineParser.parse(arguments) }
    }
}

@MainActor
struct LocalAPIModelTests {
    let controller = IslandController()
    let model = LocalAPIModel()

    init() { model.context = IslandContext(featureID: "localAPI", sink: controller) }

    @Test func followsATaskFromStartToFinish() {
        #expect(model.handle(APIRequest(.show, id: "build", title: "Build", icon: "hammer.fill")).ok)
        #expect(model.handle(APIRequest(.progress, id: "build", value: 0.5)).ok)
        #expect(model.items["build"]?.title == "Build")
        #expect(model.items["build"]?.icon == "hammer.fill")
        #expect(model.items["build"]?.state == .progress(0.5))
        #expect(controller.entries.count == 1)
        #expect(model.handle(APIRequest(.finish, id: "build", success: true)).ok)
        #expect(model.items.isEmpty)
        #expect(controller.current?.activity.priority == .critical)
        #expect(model.handle(APIRequest(.dismiss, id: "build")).ok)
        #expect(controller.entries.isEmpty)
    }

    @Test func refusesUnknownSymbolsAndTooManyItems() {
        #expect(!model.handle(APIRequest(.notify, title: "x", icon: "not.a.symbol")).ok)
        for index in 0..<LocalAPIModel.capacity {
            #expect(model.handle(APIRequest(.show, id: "\(index)", title: "x")).ok)
        }
        #expect(!model.handle(APIRequest(.show, id: "extra", title: "x")).ok)
        #expect(model.handle(APIRequest(.clear)).ok)
        #expect(controller.entries.isEmpty)
    }

    @Test func dropsItemsWhoseProcessDied() throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/true")
        try process.run()
        process.waitUntilExit()
        _ = model.handle(APIRequest(.show, id: "dead", title: "x", pid: process.processIdentifier))
        _ = model.handle(APIRequest(.show, id: "alive", title: "x", pid: getpid()))
        model.removeDeadProcesses()
        #expect(model.items.keys.sorted() == ["alive"])
    }
}

struct APISocketTests {
    @Test func aQuestionEndsWithItsAsker() async throws {
        let path = "/tmp/nesos-test-\(UUID().uuidString.prefix(8)).sock"
        let (ended, end) = AsyncStream.makeStream(of: Bool.self)
        let server = try APIServer(path: path) { _ in
            try? await Task.sleep(for: .seconds(20))
            end.yield(Task.isCancelled)
            return APIResponse()
        }
        defer { server.stop() }
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/nc")
        process.arguments = ["-U", path]
        let input = Pipe()
        process.standardInput = input
        try process.run()
        input.fileHandleForWriting.write(Data("{\"command\":\"ask\",\"title\":\"x\"}\n".utf8))
        try await Task.sleep(for: .milliseconds(500))
        process.terminate()
        var results = ended.makeAsyncIterator()
        #expect(await results.next() == true)
    }

    @Test func answersOverTheSocket() async throws {
        let path = "/tmp/nesos-test-\(UUID().uuidString.prefix(8)).sock"
        let server = try APIServer(path: path) { request in
            request.title == "no" ? APIResponse(error: "refused") : APIResponse()
        }
        let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
        let client = APIClient(path: path)
        _ = try await Task.detached { try client.send(APIRequest(.ping)) }.value
        await #expect(throws: APIError("refused")) {
            _ = try await Task.detached { try client.send(APIRequest(.notify, title: "no")) }.value
        }
        await #expect(throws: APIError.self) {
            _ = try await Task.detached { try client.send(APIRequest(.progress, id: "a", value: 4)) }.value
        }
        #expect(throws: APIError.self) { try APIServer(path: path) { _ in APIResponse() } }
        try client.send(APIRequest(.ping))
        server.stop()
        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(throws: APIError.self) { _ = try client.send(APIRequest(.ping)) }
    }
}

@MainActor
struct QuestionTests {
    let controller = IslandController()
    let model = LocalAPIModel()

    init() { model.context = IslandContext(featureID: "localAPI", sink: controller) }

    private func ask(_ id: String = "s") async -> Task<APIResponse, Never> {
        let count = model.pendingQuestions.count
        let task = Task { await model.respond(to: APIRequest(.ask, id: id, title: "Bash", body: "ls")) }
        while model.pendingQuestions.count == count { await Task.yield() }
        return task
    }

    @Test(arguments: [APIDecision.allow, .deny]) func returnsTheAnswer(_ decision: APIDecision) async {
        let task = await ask()
        #expect(controller.isExpanded)
        #expect(controller.current?.activity.showsOnLockScreen == false)
        model.answer(model.pendingQuestions[0], with: decision)
        #expect(await task.value.decision == decision)
        #expect(!controller.isExpanded)
        #expect(controller.entries.isEmpty)
    }

    @Test func leavesWithoutAnAnswer() async {
        let cancelled = await ask()
        cancelled.cancel()
        #expect(await cancelled.value.decision == nil)

        let first = await ask("a")
        let other = await ask("b")
        #expect(model.handle(APIRequest(.finish, id: "a", success: true)).ok)
        #expect(await first.value.decision == nil)
        #expect(model.pendingQuestions.count == 1)
        model.clear()
        #expect(await other.value.decision == nil)
        #expect(controller.entries.isEmpty)
    }

    @Test func revealsHiddenCharacters() {
        #expect(Invisibles.reveal("ls\u{202E}\n\tx\u{1B}") == "ls⟨U+202E⟩\n\tx⟨U+1B⟩")
    }
}

struct QuestionLimitTests {
    @Test func neverShortensAQuestion() {
        let long = String(repeating: "x", count: APIRequest.maximumQuestion + 1)
        #expect(throws: APIError.self) { try APIRequest(.ask, title: "Bash", body: long).validated() }
    }
}

struct CommandInstallerTests {
    @Test func linksWithoutReplacingAnotherCommand() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "nesos-install-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let helpers = root.appending(path: "Nesos.app/Contents/Helpers")
        let folder = root.appending(path: "bin")
        try FileManager.default.createDirectory(at: helpers, withIntermediateDirectories: true)
        let command = helpers.appending(path: "nesos")
        try Data().write(to: command)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: command.path)

        let link = try CommandInstaller.install(command: command, folders: [folder])
        #expect(CommandInstaller.installedLink(command: command, folders: [folder]) == link)
        _ = try CommandInstaller.install(command: command, folders: [folder])

        try FileManager.default.removeItem(at: link)
        try Data("mine".utf8).write(to: link)
        #expect(throws: (any Error).self) { try CommandInstaller.install(command: command, folders: [folder]) }
        #expect(try String(contentsOf: link, encoding: .utf8) == "mine")
    }
}
