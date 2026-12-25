@testable import FeatureWidgets
import Foundation
import NesosKit
import NesosSystem
import SwiftUI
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

    @Test func aChartOfExtremesStillHasPlaces() throws {
        let content = try WidgetContent.read(Data(#"{ "chart": [-1.7e308, 0, 1.7e308] }"#.utf8))
        #expect(content.points == [0, 0.5, 1])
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
        let content = try await WidgetsModel.execute(script, ["a b; $(id)"]).get()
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

    @Test func theClosedIslandGetsAShortText() throws {
        #expect(try read(#"{"value":"41 h 56","compact":"42 h"}"#).glance == "42 h")
        #expect(try read(#"{"value":612}"#).glance == "612")
        #expect(try read(#"{"rows":[{"label":"A","value":"OK"}]}"#).glance == "OK")
        #expect(try read("{}").glance == nil)
        let long = WidgetPin(file: "a.sh", name: "A", content: try read(#"{"value":"a very long value indeed"}"#), hasFailed: false)
        #expect(long.text == "a very long valu")
        #expect(WidgetPin(file: "a.sh", name: "A", content: nil, hasFailed: true).color == .orange)
    }

    @Test func onlyAWidgetThatIsOnCanBePinned() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try script("echo {}", in: folder)
        var saved: [String?] = []
        let model = WidgetsModel(folder: folder, active: ["test.sh"], savePinned: { saved.append($0) }) { _ in }
        model.scan()
        #expect(model.pin == nil)
        model.setPinned("test.sh")
        #expect(model.pin?.file == "test.sh")
        model.setActive("test.sh", false)
        #expect(model.pin == nil)
        try model.remove("test.sh").map { try FileManager.default.removeItem(at: $0) }
        #expect(model.pinned == nil)
        #expect(saved == ["test.sh", nil])
    }

    @Test func whatIsTypedWaitsForTheScript() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = try script(#"sleep 0.2; [ -n "$1" ] && echo "$1:$2" >> log; echo "{\"input\":{\"action\":\"add\"}}""#, in: folder)
        let model = WidgetsModel(folder: folder, active: ["test.sh"]) { _ in }
        model.scan()
        model.run(script)
        model.run(script, action: "add", text: "one; $(id)")
        model.run(script, action: "add", text: "-n two")
        let log = folder.appending(path: "log")
        for _ in 0..<60 where (try? String(contentsOf: log, encoding: .utf8))?.contains("two") != true { try await Task.sleep(for: .milliseconds(50)) }
        #expect(try String(contentsOf: log, encoding: .utf8) == "add:one; $(id)\nadd:-n two\n")
        #expect(model.states["test.sh"]?.content?.input?.action == "add")
    }

    @Test func aCountdownTakesTheTwoFormsOfADate() throws {
        let content = try read(#"{"value":"soon","until":1798740000,"rows":[{"label":"A","until":"2026-12-31T18:00:00Z"},{"label":"B","until":"2026-12-31T18:00:00.000Z"}]}"#)
        #expect(content.ends == Array(repeating: Date(timeIntervalSince1970: 1_798_740_000), count: 3))
        #expect(content.glanceClock == .until(Date(timeIntervalSince1970: 1_798_740_000)))
        #expect(try read(#"{"until":1798740000,"compact":"NYE"}"#).glanceClock == nil)
        #expect(try read(#"{"value":1,"rows":[{"label":"A","until":1798740000}]}"#).glanceClock == nil)
        for bad in [#""tomorrow""#, "1798740000000", "-1", "true"] {
            #expect(throws: WidgetFailure.self) { try read(#"{"until":\#(bad)}"#) }
        }
    }

    @Test(arguments: [
        (0, "0:00"), (59, "0:59"), (3599, "59:59"), (3600, "1h"), (3660, "1h 1m"), (86399, "23h 59m"),
        (86400, "1d"), (2 * 86400 + 3 * 3600 + 3599, "2d 3h"),
    ])
    func countdownsAreShort(_ left: Int, _ text: String) {
        #expect(WidgetCountdown.text(left, locale: Locale(identifier: "en_US")) == text)
    }

    @Test func countdownsRedrawOnlyWhenTheirTextChanges() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let all = Array(WidgetCountdown(end: start + 3725.5).entries(from: start, mode: .normal))
        #expect(all.last == .distantFuture)
        let dates = all.dropLast()
        // 1 h 2, 1 h 1, 1 h, then each second of the last hour, 59:59 to 0:00.
        #expect(dates.count == 3 + 3600)
        let texts = dates.map { WidgetCountdown.text(WidgetCountdown.left(until: start + 3725.5, at: $0)) }
        #expect(Set(texts).count == texts.count)
        #expect(texts.last == "0:00")
        #expect(Array(WidgetCountdown(end: start - 5).entries(from: start, mode: .normal)) == [start, .distantFuture])
    }

    @Test func aStopwatchTakesThePlaceOfTheValue() throws {
        let start = Date(timeIntervalSince1970: 1_798_740_000)
        let content = try read(#"{"value":"5 min","since":1798740000,"rows":[{"label":"A","since":"2026-12-31T18:00:00Z"}]}"#)
        #expect(content.glanceClock == .since(start) && content.rows?.first?.clock == .since(start))
        #expect(content.ends.isEmpty, "nothing ends: the script has no reason to run sooner")
        #expect(try read(#"{"since":1798740000}"#).hasValues)
        #expect(try read(#"{"since":1798740000,"compact":"Work"}"#).glanceClock == nil)
        #expect(try read(#"{"since":5,"until":1798740000}"#).clock == .until(start))
        #expect(throws: WidgetFailure.self) { try read(#"{"since":"yesterday"}"#) }
    }

    @Test(arguments: [(0, "0:00"), (65, "1:05"), (3600, "1:00:00"), (86399, "23:59:59"), (86400, "1d"), (2 * 86400 + 3 * 3600 + 3599, "2d 3h")])
    func timeSpentIsToTheSecondForADay(_ spent: Int, _ text: String) {
        #expect(WidgetStopwatch.text(spent, locale: Locale(identifier: "en_US")) == text)
    }

    @Test func stopwatchesRedrawOnlyWhenTheirTextChanges() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        func texts(from date: Date, _ count: Int) -> [String] {
            WidgetStopwatch(start: start).entries(from: date, mode: .normal).prefix(count).map {
                WidgetStopwatch.text(WidgetStopwatch.spent(since: start, at: $0), locale: Locale(identifier: "en_US"))
            }
        }
        #expect(texts(from: start + 3598.4, 4) == ["59:58", "59:59", "1:00:00", "1:00:01"])
        #expect(texts(from: start + 86398.4, 4) == ["23:59:58", "23:59:59", "1d", "1d 1h"])
        #expect(texts(from: start - 30, 3) == ["0:00", "0:01", "0:02"], "a start to come waits at zero")
    }

    private func alerts(_ ids: String...) throws -> [WidgetAlert] {
        try read(#"{"alerts":[\#(ids.map { #"{"id":"\#($0)","title":"\#($0)"}"# }.joined(separator: ","))]}"#).alerts ?? []
    }

    @Test func anAlertShowsOnce() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var memory = AlertMemory(knowing: try alerts("old"), at: start)
        #expect(memory.take(try alerts("old"), at: start) == [])
        #expect(memory.take(try alerts("old", "a", "b"), at: start + 60).map(\.key) == ["a", "b"])
        #expect(memory.take(try alerts("old", "a", "b"), at: start + 200) == [])
        // Gone, then back too soon.
        #expect(memory.take([], at: start + 300) == [])
        #expect(memory.take(try alerts("a"), at: start + 600) == [])
        // Still there after a night asleep: not new.
        #expect(memory.take(try alerts("a"), at: start + 40000) == [])
        #expect(memory.take([], at: start + 50000) == [])
        #expect(memory.take(try alerts("a"), at: start + 50100).map(\.key) == ["a"])
        #expect(try JSONDecoder().decode(AlertMemory.self, from: JSONEncoder().encode(memory)) == memory)
    }

    @Test func alertsCannotFlood() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var memory = AlertMemory(knowing: [], at: start)
        #expect(memory.take(try alerts("a"), at: start).count == 1)
        // Too soon: kept for later, as it still holds.
        #expect(memory.take(try alerts("a", "b"), at: start + 10) == [])
        #expect(memory.take(try alerts("a", "b"), at: start + 61).map(\.key) == ["b"])
        let shown = try (0..<50).filter { try !memory.take(alerts("n\($0)"), at: start + 200 + Double($0) * 61).isEmpty }
        #expect(shown.count == AlertMemory.hourly - 2)
        // Turned off, they are seen but not shown: turning them on again brings none back.
        var quiet = AlertMemory(knowing: [], at: start)
        #expect(quiet.take(try alerts("a"), isMuted: true, at: start) == [])
        #expect(quiet.take(try alerts("a"), at: start + 1000) == [])
        #expect(try read(#"{"alerts":[{"title":1},{"title":2},{"title":3},{"title":4},{"title":5},{"title":6}]}"#).alerts?.count == 5)
    }

    /// A model whose script, from the gallery or not, ran once and printed this.
    private func ran(_ json: String, isListed: Bool = true, in folder: URL) async throws -> WidgetsModel {
        _ = try script("echo '\(json)'", in: folder)
        let model = WidgetsModel(folder: folder, active: ["test.sh"], installed: isListed ? ["test.sh": "x"] : [:]) { _ in }
        model.scan()
        #expect(model.isDue("test.sh"))
        model.tick()
        for _ in 0..<100 where model.states["test.sh"]?.isRunning != false { try await Task.sleep(for: .milliseconds(30)) }
        #expect(model.states["test.sh"]?.content != nil)
        return model
    }

    @Test func whatNobodySeesRunsLessOften() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        func due(_ model: WidgetsModel, in seconds: Int) -> Bool { model.isDue("test.sh", at: .now + .seconds(seconds)) }

        let model = try await ran(#"{"refresh":60}"#, in: folder)
        #expect(!due(model, in: 61))
        #expect(due(model, in: 901))
        model.watch("test.sh")
        model.watch("test.sh")
        model.unwatch("test.sh")
        #expect(due(model, in: 61))
        model.unwatch("test.sh")
        model.unwatch("test.sh")
        #expect(!due(model, in: 61))
        model.setPinned("test.sh")
        #expect(due(model, in: 61))
        model.setPinned(nil)
        model.desktop.add("test.sh", screen: "x", area: CGSize(width: 1000, height: 800))
        #expect(due(model, in: 61))

        let alerting = try await ran(#"{"refresh":60,"alerts":[]}"#, in: folder)
        #expect(due(alerting, in: 61))
        alerting.setMuted("test.sh", true)
        #expect(!due(alerting, in: 61))
        #expect(due(try await ran(#"{"refresh":60,"background":true}"#, in: folder), in: 61))
        #expect(due(try await ran(#"{"refresh":60}"#, isListed: false, in: folder), in: 61))
        #expect(!due(try await ran(#"{"refresh":3600}"#, in: folder), in: 901))
    }

    @Test func theEndOfACountdownRunsTheScriptOnce() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let end = Date.now + 100
        let model = try await ran(#"{"refresh":3600,"rows":[{"label":"A","until":\#(end.timeIntervalSince1970)}]}"#, in: folder)
        #expect(!model.isDue("test.sh", at: .now + .seconds(99), date: end - 1))
        #expect(model.isDue("test.sh", at: .now + .seconds(101), date: end + 1))
        let late = try await ran(#"{"refresh":3600,"until":1000}"#, in: folder)
        #expect(!late.isDue("test.sh", at: .now + .seconds(101), date: end))
    }

    @Test func alertsReachTheIslandOnceTheyAreNew() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try script(#"[ -e now ] && echo '{"alerts":[{"title":"Down"}]}' || echo '{"alerts":[]}'"#, in: folder)
        var saved: [String: AlertMemory] = [:]
        let model = WidgetsModel(folder: folder, active: ["test.sh"], saveAlerts: { saved = $0 }) { _ in }
        var said: [String] = []
        model.announce = { alerts, script, content in
            said += alerts.map(\.title.text)
            #expect(IslandActivity.alerts(alerts, of: script, content: content)?.page?.rawValue == "widgets/test.sh")
        }
        model.scan()
        func run() async throws {
            model.run(try #require(model.pages.first))
            for _ in 0..<100 where model.states["test.sh"]?.isRunning != false { try await Task.sleep(for: .milliseconds(30)) }
        }
        try await run()
        try Data().write(to: folder.appending(path: "now"))
        try await run()
        try await run()
        #expect(said == ["Down"])
        #expect(saved.keys.sorted() == ["test.sh"])
        model.setActive("test.sh", false)
        #expect(saved.isEmpty)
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

@MainActor
struct GalleryTests {
    private let code = "#!/bin/bash\necho '{}'\n"

    private func widget(_ code: String, file: String = "clock.sh") -> GalleryWidget {
        GalleryWidget(
            id: "clock", name: "Clock", author: "alex", description: "The time", icon: nil, color: nil, category: "Everyday",
            requires: [], file: file, sha256: WidgetGallery.hash(Data(code.utf8))
        )
    }

    private func withModel(_ body: (WidgetsModel, URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "nesos-gallery-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(WidgetsModel(folder: folder, active: ["clock.sh"]) { _ in }, folder)
    }

    @Test func aLinkFindsAnInstalledWidgetWithoutTheList() throws {
        try withModel { model, _ in
            #expect(model.file(ofWidget: "clock") == nil)
            try model.install(widget(code, file: "clock.py"), script: Data(code.utf8))
            #expect(model.file(ofWidget: "clock") == "clock.py")
            #expect(model.file(ofWidget: "other") == nil)
        }
    }

    @Test func installedWidgetsAreOnAtOnce() throws {
        try withModel { model, folder in
            try model.install(widget(code), script: Data(code.utf8))
            #expect(model.standing(of: widget(code)) == .current)
            #expect(model.scripts.first?.isExecutable == true)
            #expect(model.pages.map(\.id) == ["clock.sh"])
        }
    }

    @Test func tooManyWidgetsLeaveTheNewOneOff() throws {
        try withModel { model, folder in
            for index in 0..<WidgetsModel.maximumActive {
                let other = widget(code, file: "w\(index).sh")
                try model.install(other, script: Data(code.utf8))
            }
            #expect(!model.canTurnOnMore)
            try model.install(widget(code), script: Data(code.utf8))
            #expect(!model.active.contains("clock.sh"))
        }
    }

    private final class MemoryStore: SecretStore, @unchecked Sendable {
        var secrets: [String: String] = [:]
        func read(_ account: String) -> String? { secrets[account] }
        func write(_ secret: String?, for account: String) { secrets[account] = secret }
    }

    @Test func widgetsComeBackFromAFile() async throws {
        let options = Data(#"[{"id":"CITY","type":"text","title":"City","default":""},{"id":"TOKEN","type":"secret","title":"Token","default":""}]"#.utf8)
        var card = widget(code)
        card.options = try JSONDecoder().decode([WidgetOption].self, from: options)
        let first = FileManager.default.temporaryDirectory.appending(path: "nesos-gallery-\(UUID().uuidString)")
        let second = FileManager.default.temporaryDirectory.appending(path: "nesos-gallery-\(UUID().uuidString)")
        defer { [first, second].forEach { try? FileManager.default.removeItem(at: $0) } }

        let old = WidgetsModel(folder: first, active: [], secretStore: MemoryStore()) { _ in }
        try old.install(card, script: Data(code.utf8))
        old.setAnswer("Lyon", to: card.options![0], of: "clock.sh")
        old.setAnswer("s3cret", to: card.options![1], of: "clock.sh")
        old.setPinned("clock.sh")
        old.desktop.add("clock.sh", screen: "1", area: CGSize(width: 1000, height: 800))
        let data = try JSONEncoder().encode(old.backup)
        #expect(!String(decoding: data, as: UTF8.self).contains("s3cret"))

        let new = WidgetsModel(folder: second, active: [], secretStore: MemoryStore()) { _ in }
        new.listed = [card]
        let backup = try JSONDecoder().decode(WidgetsBackup.self, from: data)
        // Without network, nothing is lost: it is for later.
        #expect(await !new.restore(backup) { _ throws(GalleryFailure) in throw .unavailable })
        #expect(await new.restore(backup) { _ throws(GalleryFailure) in Data(code.utf8) })
        #expect(new.pages.map(\.id) == ["clock.sh"] && new.pinned == "clock.sh" && new.desktop.place(of: "clock.sh") != nil)
        #expect(new.answer(card.options![0], of: "clock.sh") == "Lyon" && new.answer(card.options![1], of: "clock.sh").isEmpty)
    }

    @Test func secretsStayOutOfThePreferences() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = Data("#!/bin/bash\necho \"{\\\"value\\\": \\\"${#NESOS_OPTION_KEY}\\\"}\"\n".utf8)
        let card = """
        {"id": "k", "name": "K", "author": "a", "description": "d", "icon": "key", "color": "teal", "category": "Other", "requires": [],
         "contacts": [], "file": "k.sh", "sha256": "\(WidgetGallery.hash(script))",
         "options": [{"id": "KEY", "type": "secret", "title": "Key", "default": ""}, {"id": "NEW", "type": "unknown", "title": "N", "default": ""}]}
        """
        let widget = try JSONDecoder().decode(GalleryWidget.self, from: Data(card.utf8))
        #expect(widget.options?.map(\.id) == ["KEY"], "an option this version does not know is left out")
        let store = MemoryStore()
        var saved = WidgetsModel.Library()
        let model = WidgetsModel(folder: folder, active: [], secretStore: store, saveLibrary: { saved = $0 }) { _ in }
        try model.install(widget, script: script)
        let key = try #require(widget.options?.first)
        model.setAnswer("s-e-c-r-e-t\n", to: key, of: "k.sh")
        #expect(model.answer(key, of: "k.sh") == "s-e-c-r-e-t")
        #expect(store.secrets == ["k.sh/KEY": "s-e-c-r-e-t"])
        #expect(!String(decoding: try JSONEncoder().encode(saved), as: UTF8.self).contains("s-e-c-r-e-t"))
        let again = WidgetsModel(folder: folder, active: ["k.sh"], library: saved, secretStore: store) { _ in }
        again.scan()
        again.tick()
        for _ in 0..<300 where again.states["k.sh"]?.content == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(again.states["k.sh"]?.content?.value.map { "\($0)" }?.contains("11") == true, "the script gets it")
        if let trashed = try model.remove("k.sh") { try? FileManager.default.removeItem(at: trashed) }
        #expect(store.secrets.isEmpty)
    }

    @Test func theKeychainKeepsAndForgets() {
        let store = KeychainStore(service: "app.nesos.test.\(UUID().uuidString)")
        #expect(store.read("a") == nil)
        store.write("one", for: "a")
        store.write("two", for: "a")
        #expect(store.read("a") == "two")
        store.write(nil, for: "a")
        #expect(store.read("a") == nil)
    }

    @Test func answersSurviveUpdatesAndReachTheScript() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "nesos-options-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        var saved = WidgetsModel.Library()
        let model = WidgetsModel(folder: folder, active: [], saveLibrary: { saved = $0 }) { _ in }
        let code = "#!/bin/bash\necho \"{\\\"value\\\":\\\"$NESOS_OPTION_CITY\\\",\\\"caption\\\":\\\"$NESOS_WIDGET\\\"}\"\n"
        var clock = widget(code)
        let city = WidgetOption(id: "CITY", type: .text, title: LocalText("City"), default: "Paris")
        clock.options = [city]
        try model.install(clock, script: Data(code.utf8))
        #expect(model.answer(city, of: "clock.sh") == "Paris")
        model.setAnswer("Lyon; $(id)\nx", to: city, of: "clock.sh")
        #expect(saved.answers["clock.sh"] == ["CITY": "Lyon; $(id)x"], "one line, kept as text")

        var newer = widget(code + "# more\n")
        newer.options = [city]
        try model.install(newer, script: Data((code + "# more\n").utf8))
        #expect(model.answer(city, of: "clock.sh") == "Lyon; $(id)x")

        model.run(try #require(model.pages.first))
        for _ in 0..<200 where model.states["clock.sh"]?.content == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.states["clock.sh"]?.content?.value?.text == "Lyon; $(id)x")
        #expect(model.states["clock.sh"]?.content?.caption?.text == "clock.sh")

        let copy = try JSONDecoder().decode(WidgetsModel.Library.self, from: JSONEncoder().encode(saved))
        #expect(copy == saved)
        model.setAnswer("Paris", to: city, of: "clock.sh")
        #expect(saved.answers["clock.sh"]?.isEmpty == true, "a default is not an answer")
        for _ in 0..<200 where model.states["clock.sh"]?.content?.value?.text != "Paris" { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.states["clock.sh"]?.content?.value?.text == "Paris", "the page follows by itself")

        let trashed = try #require(try model.remove("clock.sh"))
        try FileManager.default.removeItem(at: trashed)
        #expect(model.scripts.isEmpty && model.active.isEmpty && model.installed.isEmpty)
        #expect(saved == WidgetsModel.Library())
    }

    @Test func unknownOptionsAndBrokenExamplesAreLeftOut() throws {
        let hash = String(repeating: "a", count: 64)
        let entry = #"""
        {"id":"a","name":"A","author":"x","description":"d","category":"Other","requires":[],"file":"a.sh","sha256":"\#(hash)",
         "contacts":["api.example.com"],"examples":{"en":{"value":3},"fr":{"color":"beige"}},
         "options":[{"id":"CITY","type":"text","title":{"en":"City","fr":"Ville"},"default":"Paris"},
                    {"id":"X","type":"hologram","title":"X","default":""},{"id":"PATH=x","type":"text","title":"P","default":""}]}
        """#
        let read = try #require(WidgetGallery.read(Data(#"{"widgets":[\#(entry)]}"#.utf8))?.first)
        #expect(read.options?.map(\.id) == ["CITY"])
        #expect(read.options?.first?.title.text(in: "fr") == "Ville")
        #expect(read.options?.first?.title.text(in: "es") == "City")
        #expect(read.example(in: "fr")?.value?.text == "3")
        #expect(read.contacts == ["api.example.com"])
    }

    @Test func daysKeepTheirNames() {
        #expect(NamedDay("2027-06-21 Summer at last")?.line == "2027-06-21 Summer at last")
        #expect(NamedDay("2027-06-21")?.name == "")
        #expect(NamedDay("soon") == nil)
    }

    @Test func citiesAreFoundInTheirZone() {
        #expect(ZoneCity.all.first { $0.matches("new york") }?.id == "America/New_York")
    }

    @Test func anotherScriptThanTheReviewedOneIsRefused() throws {
        try withModel { model, folder in
            #expect(throws: GalleryFailure.changed) { try model.install(widget(code), script: Data("#!/bin/bash\nrm x".utf8)) }
            #expect(!FileManager.default.fileExists(atPath: folder.path))
        }
    }

    @Test func yourOwnScriptIsNeverReplaced() throws {
        try withModel { model, folder in
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("mine".utf8).write(to: folder.appending(path: "clock.sh"))
            model.scan()
            #expect(throws: GalleryFailure.nameTaken("clock.sh")) { try model.install(widget(code), script: Data(code.utf8)) }
            #expect(model.source(of: "clock.sh") == "mine")
        }
    }

    @Test func updatesAreNoticed() throws {
        try withModel { model, folder in
            try model.install(widget(code), script: Data(code.utf8))
            let newer = code + "# more\n"
            #expect(model.standing(of: widget(newer)) == .outdated)
            try Data((code + "# mine\n").utf8).write(to: folder.appending(path: "clock.sh"))
            #expect(model.standing(of: widget(newer)) == .edited)
            model.setActive("clock.sh", true)
            try model.install(widget(newer), script: Data(newer.utf8))
            #expect(model.standing(of: widget(newer)) == .current)
            #expect(model.active.contains("clock.sh"))
        }
    }

    @Test(arguments: ["../x.sh", ".zshrc", "a/b.sh", "clock", "Clock.sh", "clock.sh\n"])
    func namesCannotLeaveTheFolder(_ file: String) {
        #expect(!widget(code, file: file).isSafe)
    }

    @Test func oneBadEntryDoesNotHideTheOthers() throws {
        let hash = String(repeating: "a", count: 64)
        let good = #"{"id":"a","name":"A","author":"x","description":"d","category":"Other","requires":["jq"],"file":"a.sh","sha256":"\#(hash)"}"#
        let list = try #require(WidgetGallery.read(Data(#"{"version":1,"widgets":[{"id":"b"},\#(good)]}"#.utf8)))
        #expect(list.map(\.id) == ["a"])
        #expect(WidgetGallery.read(Data("<html>".utf8)) == nil)
    }

    @Test func cardsFollowTheLanguage() {
        var clock = widget(code)
        clock.translations = ["fr": GalleryWidget.Card(name: "Horloge", description: "L'heure")]
        #expect(clock.card(in: "fr").name == "Horloge")
        #expect(clock.card(in: "es").name == "Clock")
    }

    @Test func changesShowBothSides() {
        let changes = ScriptChange.between("a\nb\nc", "a\nB\nc\nd")
        #expect(changes.map(\.text) == ["a", "b", "B", "c", "d"])
        #expect(changes.map(\.kind) == [.same, .removed, .added, .same, .added])
        #expect(ScriptChange.between(nil, "a\nb").allSatisfy { $0.kind == .same })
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
