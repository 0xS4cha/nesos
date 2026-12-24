@testable import FeatureWidgets
import Foundation
@testable import NesosAPI
import NesosSystem
import Testing

struct WidgetWorkshopTests {
    private func check(_ text: String) -> WidgetCheck { WidgetCheck(Data(text.utf8)) }

    /// What the tool says and what Nesos does must never part.
    @Test(arguments: [
        #"{}"#, #"[]"#, #""#, #"{"title":"#, #"{"title":"a","value":12.5,"compact":1}"#, #"{"title":true}"#, #"{"value":null}"#, #"{"value":1e999}"#,
        #"{"color":"mint"}"#, #"{"color":"Mint"}"#, #"{"icon":3}"#, #"{"progress":"0.4"}"#, #"{"progress":4}"#, #"{"chart":[1,2]}"#, #"{"chart":[1,null]}"#, #"{"chart":3}"#,
        #"{"until":1800000000}"#, #"{"until":-1}"#, #"{"until":1e12}"#, #"{"until":"2027-01-31T18:00:00Z"}"#, #"{"until":"2027-01-31T18:00:00.250Z"}"#, #"{"until":"tomorrow"}"#, #"{"since":1800000000}"#, #"{"since":"tomorrow"}"#, #"{"since":-1,"value":1}"#, #"{"rows":[{"label":"a","since":5}]}"#, #"{"until":"2027-01-31"}"#,
        #"{"rows":[{"label":"a","value":1,"url":"https://a.b","action":"x","progress":0.2,"until":5}]}"#, #"{"rows":[{"value":1}]}"#, #"{"rows":[{"label":null}]}"#, #"{"rows":{}}"#, #"{"rows":["a"]}"#,
        #"{"rows":[{"label":"a","url":"ftp://a.b"}]}"#, #"{"rows":[{"label":"a","url":"https://"}]}"#, #"{"rows":[{"label":"a","action":1}]}"#,
        #"{"buttons":[{"title":"a"}]}"#, #"{"buttons":[{"action":"a"}]}"#, #"{"input":{"action":"a","placeholder":2}}"#, #"{"input":{}}"#, #"{"input":"a"}"#,
        #"{"alerts":[{"title":"a","id":"b","text":"c","icon":"d","color":"red"}]}"#, #"{"alerts":[{"id":"b"}]}"#, #"{"alerts":[{"title":"a","id":4}]}"#,
        #"{"refresh":1}"#, #"{"refresh":"60"}"#, #"{"background":true}"#, #"{"background":1}"#, #"{"background":"true"}"#, #"{"other":[1]}"#, #"{"image":"https://a.b/c.jpg"}"#, #"{"image":"http://a.b/c.jpg"}"#, #"{"image":"a.jpg"}"#, #"{"image":"https://me:pw@a.b/c"}"#, #"{"image":"https://a.b:8443/c"}"#, #"{"image":"https:///c"}"#, #"{"image":2}"#, #"{"rows":[{"label":"a","image":"https://a.b/c"}]}"#, #"{"rows":[{"label":"a","image":"file:///etc/hosts"}]}"#, #"{} {}"#,
    ]) func agreesWithNesos(_ text: String) {
        let isShown = (try? WidgetContent.read(Data(text.utf8))) != nil
        #expect(check(text).errors.isEmpty == isShown, "\(check(text).errors)")
    }

    @Test func errorsSayWhere() {
        let found = check(#"{ "colour": "red", "color": "rouge", "rows": [{ "label": "a" }, { "value": 2 }], "refresh": 2, "buttons": [{ "title": "b" }] }"#)
        #expect(found.errors.map(\.path) == ["color", "rows[1].label"])
        #expect(found.warnings.map(\.description) == [
            "colour: unknown key, left out. Did you mean color?", "refresh: must be between 5 and 86400",
            "buttons[0]: does nothing: give it an action or a url",
        ])
        #expect(check("{\n  \"title\": \"a\"\n  \"value\": 2\n}").errors.map(\.message) == ["not valid JSON, line 3: \"value\": 2"])
        #expect(!check(#"{"title":"a",}"#).errors.isEmpty, "stricter than Nesos, which puts up with it")
        #expect(check(" \n").errors.map(\.message) == ["the script printed nothing"])
    }

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "nesos-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func script(_ text: String, in folder: URL) throws -> URL {
        let url = folder.appending(path: "a.sh")
        try Data(text.utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    @Test func aNewWidgetWorksAtOnce() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = try WidgetWorkshop.create("my-widget", in: folder)
        #expect(try WidgetWorkshop.script(named: folder.appending(path: "my-widget").path).lastPathComponent == "my-widget.sh")
        let output = try WidgetWorkshop.run(script)
        #expect(output.status == 0 && output.errors.isEmpty)
        for data in [output.data, try Data(contentsOf: script.deletingLastPathComponent().appending(path: "example.json"))] {
            let found = WidgetCheck(data)
            #expect(found.errors.isEmpty && found.warnings.isEmpty)
            #expect(try WidgetContent.read(data).title?.text == "My widget")
        }
        #expect(throws: APIError.self, "it never replaces one") { try WidgetWorkshop.create("my-widget", in: folder) }
        for name in ["My", "../a", "a b", "", "-a", "a.sh"] {
            #expect(throws: APIError.self) { try WidgetWorkshop.create(name, in: folder) }
        }
    }

    @Test func itRunsAsInNesos() throws {
        #expect(WidgetWorkshop.toolFolders == CommandRunner.toolFolders)
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data(#"{ "options": [{ "id": "CITY", "type": "text", "title": "City", "default": "Paris" }] }"#.utf8).write(to: folder.appending(path: "widget.json"))
        setenv("ONLY_IN_THE_TERMINAL", "1", 1)
        defer { unsetenv("ONLY_IN_THE_TERMINAL") }
        let output = try WidgetWorkshop.run(try script("#!/bin/sh\necho \"$NESOS_WIDGET|$NESOS_OPTION_CITY|$ONLY_IN_THE_TERMINAL|$1|$2|$(basename \"$PWD\")\"", in: folder), ["add", "a b"])
        #expect(String(decoding: output.data, as: UTF8.self) == "a.sh|Paris||add|a b|\(folder.lastPathComponent)\n")
        #expect(try WidgetWorkshop.run(try script("#!/bin/sh\necho no >&2\nexit 3", in: folder)).status == 3)
    }

    @Test func whatNeverEndsIsStopped() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let start = Date.now
        #expect(throws: APIError.self) { try WidgetWorkshop.run(try script("#!/bin/sh\nexec sleep 20", in: folder), timeout: 0.5) }
        #expect(throws: APIError.self) { try WidgetWorkshop.run(try script("#!/bin/sh\nexec yes", in: folder)) }
        #expect(throws: APIError.self, "no first line") { try WidgetWorkshop.run(try script("echo 1", in: folder)) }
        #expect(Date.now.timeIntervalSince(start) < 5)
    }

    @Test func theCommandsAreRead() throws {
        #expect(try CommandLineParser.parse(["widget", "new", "a", "--in", "widgets"]) == .newWidget(name: "a", folder: "widgets"))
        #expect(try CommandLineParser.parse(["widget", "check", "a.sh", "add", "--", "--x"]) == .checkWidget("a.sh", arguments: ["add", "--x"]))
        for words in [["widget"], ["widget", "new"], ["widget", "new", "a", "b"], ["widget", "check"], ["widget", "check", "a", "--in", "b"]] {
            #expect(throws: APIError.self) { try CommandLineParser.parse(words) }
        }
    }
}
