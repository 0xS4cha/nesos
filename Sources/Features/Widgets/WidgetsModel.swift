import AppKit
import Foundation
import NesosKit
import NesosSystem

nonisolated struct WidgetScript: Identifiable, Equatable, Sendable {
    let id: String
    let url: URL
    let modified: Date
    let isExecutable: Bool

    var name: String { url.deletingPathExtension().lastPathComponent }

    static func list(in folder: URL) -> [WidgetScript] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles
        )) ?? []
        return files
            .compactMap { file in
                let target = file.resolvingSymlinksInPath()
                guard let values = try? target.resourceValues(forKeys: keys), values.isDirectory != true else { return nil }
                return WidgetScript(
                    id: file.lastPathComponent, url: file, modified: values.contentModificationDate ?? .distantPast,
                    isExecutable: FileManager.default.isExecutableFile(atPath: target.path)
                )
            }
            .sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }
}

@MainActor
@Observable
final class WidgetsModel {
    struct State: Equatable {
        var content: WidgetContent?
        var failure: WidgetFailure?
        var isRunning = false
    }

    static let maximumActive = 8

    let folder: URL
    private(set) var scripts: [WidgetScript] = []
    private(set) var states: [String: State] = [:]
    private(set) var active: Set<String>

    @ObservationIgnored private let save: ([String]) -> Void
    @ObservationIgnored private var due: [String: ContinuousClock.Instant] = [:]
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]

    init(folder: URL, active: [String], save: @escaping ([String]) -> Void) {
        self.folder = folder
        self.active = Set(active)
        self.save = save
    }

    var pages: [WidgetScript] {
        Array(scripts.filter { active.contains($0.id) && $0.isExecutable }.prefix(Self.maximumActive))
    }

    func setActive(_ id: String, _ isActive: Bool) {
        if isActive {
            active.insert(id)
            due[id] = nil
        } else {
            active.remove(id)
            forget(id)
        }
        save(active.sorted())
    }

    func scan() {
        let found = WidgetScript.list(in: folder)
        guard found != scripts else { return }
        for old in scripts where !found.contains(old) { forget(old.id) }
        scripts = found
    }

    /// Runs the scripts whose time has come.
    func tick() {
        for script in pages where due[script.id].map({ $0 <= .now }) ?? true { run(script) }
    }

    func run(_ script: WidgetScript, action: String? = nil) {
        guard tasks[script.id] == nil else { return }
        states[script.id, default: State()].isRunning = true
        tasks[script.id] = Task {
            let result = await Self.execute(script, action: action)
            guard !Task.isCancelled else { return }
            tasks[script.id] = nil
            var state = State(content: states[script.id]?.content)
            switch result {
            case .success(let content): state.content = content
            case .failure(let failure): state.failure = failure
            }
            if states[script.id] != state { states[script.id] = state }
            due[script.id] = .now + (state.content?.interval ?? .seconds(60))
        }
    }

    func stop() {
        scripts.forEach { forget($0.id) }
    }

    func addExample() throws {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        var file = folder.appending(path: "example.sh")
        var number = 2
        while files.fileExists(atPath: file.path) {
            file = folder.appending(path: "example-\(number).sh")
            number += 1
        }
        try Data(Self.example.utf8).write(to: file, options: .withoutOverwriting)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        setActive(file.lastPathComponent, true)
        scan()
    }

    func openFolder() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    private func forget(_ id: String) {
        tasks.removeValue(forKey: id)?.cancel()
        states[id] = nil
        due[id] = nil
    }

    nonisolated static func execute(_ script: WidgetScript, action: String? = nil) async -> Result<WidgetContent, WidgetFailure> {
        do {
            let output = try await CommandRunner.run(
                script.url, action.map { [$0] } ?? [],
                environment: CommandRunner.environment(adding: ["NESOS_WIDGET": script.id]),
                folder: script.url.deletingLastPathComponent()
            )
            guard output.status == 0 else { return .failure(.failed(output.status, output.errors)) }
            return .success(try WidgetContent.read(output.output))
        } catch let failure as WidgetFailure {
            return .failure(failure)
        } catch CommandRunner.Failure.timedOut {
            return .failure(.timedOut)
        } catch CommandRunner.Failure.tooMuchOutput {
            return .failure(.invalid(String(localized: "The script printed more than 64 KB.")))
        } catch CommandRunner.Failure.cannotStart(let reason) {
            return .failure(.notStarted(reason))
        } catch {
            return .failure(.notStarted(error.localizedDescription))
        }
    }

    static let example = #"""
    #!/bin/bash
    # A Nesos widget: print one JSON object, Nesos draws the page.
    # Every key is optional. Edit this file and save: the page follows.
    # All the keys: https://github.com/0xS4cha/nesos/blob/main/docs/widgets.md

    export LC_ALL=C

    # A button runs this script again, with its "action" as first argument.
    if [ "$1" = "sleep" ]; then
        pmset displaysleepnow
    fi

    load=$(sysctl -n vm.loadavg | awk '{print $2}')
    cores=$(sysctl -n hw.ncpu)
    processes=$(ps -A | wc -l | tr -d ' ')
    days=$(( ($(date +%s) - $(sysctl -n kern.boottime | sed 's/.*{ sec = \([0-9]*\).*/\1/')) / 86400 ))

    cat <<JSON
    {
      "title": "My Mac",
      "icon": "laptopcomputer",
      "color": "mint",
      "value": "$load",
      "caption": "load, for $cores cores",
      "progress": $(awk "BEGIN { l = $load / $cores; print (l > 1 ? 1 : l) }"),
      "rows": [
        { "icon": "square.stack.3d.up", "label": "Processes", "value": $processes },
        { "icon": "power", "label": "Days since restart", "value": $days },
        { "icon": "book", "label": "How widgets work", "url": "https://github.com/0xS4cha/nesos/blob/main/docs/widgets.md" }
      ],
      "buttons": [ { "title": "Sleep display", "action": "sleep" } ],
      "refresh": 10
    }
    JSON

    """#
}
