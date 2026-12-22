@testable import FeatureWidgets
import Foundation
import NesosSystem
import Testing

@MainActor
struct WidgetsTests {
    private func read(_ json: String) throws -> WidgetContent { try WidgetContent.read(Data(json.utf8)) }

    private func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "nesos-widgets-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func script(_ text: String, in folder: URL, mode: Int = 0o755) throws -> WidgetScript {
        let file = folder.appending(path: "test.sh")
        try Data(("#!/bin/bash\n" + text).utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
        return try #require(WidgetScript.list(in: folder).first)
    }

    @Test func numbersAndTextBothWork() throws {
        let content = try read(#"{"value":"12 °C","rows":[{"label":"A","value":3}],"chart":[2,4,3]}"#)
        #expect(content.value?.text == "12 °C")
        #expect(content.rows?.first?.value?.text == "3")
        #expect(content.points == [0, 1, 0.5])
        #expect(content.interval == .seconds(60))
    }

    @Test func refreshStaysInItsRange() throws {
        #expect(try read(#"{"refresh":0}"#).interval == .seconds(5))
        #expect(try read(#"{"refresh":1e12}"#).interval == .seconds(86400))
    }

    @Test func mistakesAreExplained() {
        #expect(throws: WidgetFailure.self) { try read("hello") }
        #expect(throws: WidgetFailure.self) { try read("") }
        #expect(throws: WidgetFailure.self) { try read(#"{"color":"beige"}"#) }
        do {
            _ = try read(#"{"rows":[{"value":"1"}]}"#)
            Issue.record("A row without a label was accepted")
        } catch {
            #expect((error as? WidgetFailure)?.message.contains("rows.[0].label") == true)
        }
    }

    @Test(arguments: ["file:///etc/passwd", "javascript:alert(1)", "x-apple.systempreferences:x", "https://"])
    func onlyWebLinksOpen(_ link: String) {
        #expect(throws: WidgetFailure.self) { try read(#"{"rows":[{"label":"A","url":"\#(link)"}]}"#) }
    }

    @Test func scriptsRunWithTheirAction() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = try script(#"echo "{\"value\":\"$1\",\"caption\":\"$NESOS_WIDGET $(basename "$PWD")\"}""#, in: folder)
        let content = try await WidgetsModel.execute(script, action: "a b; $(id)").get()
        #expect(content.value?.text == "a b; $(id)")
        #expect(content.caption?.text == "test.sh \(folder.lastPathComponent)")
    }

    @Test func failuresShowTheLastError() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = try script("echo first >&2; echo no network >&2; exit 3", in: folder)
        #expect(await WidgetsModel.execute(script) == .failure(.failed(3, "first\nno network\n")))
    }

    @Test func theExampleWorks() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var saved: [String] = []
        let model = WidgetsModel(folder: folder, active: []) { saved = $0 }
        try model.addExample()
        #expect(saved == ["example.sh"])
        let content = try await WidgetsModel.execute(try #require(model.pages.first)).get()
        #expect(content.rows?.count == 3)
        #expect(content.progress != nil)
    }

    @Test func newScriptsWaitForPermission() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try script("echo {}", in: folder)
        let model = WidgetsModel(folder: folder, active: []) { _ in }
        model.scan()
        #expect(model.scripts.count == 1)
        #expect(model.pages.isEmpty)
        model.tick()
        #expect(model.states.isEmpty)
    }
}

struct CommandRunnerTests {
    private let shell = URL(filePath: "/bin/sh")

    @Test func slowProgramsAreStoppedWithTheirChildren() async throws {
        let mark = "31.\(Int.random(in: 100_000...999_999))"
        await #expect(throws: CommandRunner.Failure.timedOut) {
            _ = try await CommandRunner.run(shell, ["-c", "sleep \(mark) & sleep \(mark)"], timeout: .milliseconds(300))
        }
        try await Task.sleep(for: .milliseconds(200))
        #expect(try await CommandRunner.run(URL(filePath: "/usr/bin/pgrep"), ["-f", "sleep \(mark)"]).status == 1)
    }

    @Test func outputIsLimited() async {
        await #expect(throws: CommandRunner.Failure.tooMuchOutput) {
            _ = try await CommandRunner.run(shell, ["-c", "yes"], maximumOutput: 10_000)
        }
    }

    @Test func cancellationStopsTheProgram() async {
        let task = Task { try await CommandRunner.run(shell, ["-c", "sleep 20"], timeout: .seconds(30)) }
        try? await Task.sleep(for: .milliseconds(200))
        let start = ContinuousClock.now
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(ContinuousClock.now - start < .seconds(3))
    }

    @Test func missingProgramsAreReported() async {
        await #expect(throws: CommandRunner.Failure.self) { _ = try await CommandRunner.run(URL(filePath: "/nope")) }
    }
}
