import Foundation
import os

/// Creates a widget, and runs one as Nesos does.
nonisolated public enum WidgetWorkshop {
    /// The same as in the app, which gives scripts neither the PATH nor the variables of the terminal.
    public static let toolFolders = ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin", NSHomeDirectory() + "/.local/bin"]
    public static let timeout = 10.0
    public static let maximumOutput = 64 * 1024

    public static var folder: URL {
        ProcessInfo.processInfo.environment["NESOS_WIDGETS"].map { URL(filePath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Nesos/Widgets")
    }

    // MARK: New

    /// Alone in the folder of Nesos, or with its card in a folder of its own, as the gallery wants it.
    @discardableResult
    public static func create(_ name: String, in parent: URL? = nil) throws -> URL {
        guard name.wholeMatch(of: /[a-z0-9][a-z0-9-]{0,40}/) != nil else {
            throw APIError("The name must be lowercase letters, digits and dashes, such as my-widget.")
        }
        let files = FileManager.default
        let folder = parent?.appending(path: name) ?? Self.folder
        let script = folder.appending(path: "\(name).sh")
        guard !files.fileExists(atPath: parent == nil ? script.path : folder.path) else {
            throw APIError("\((parent == nil ? script : folder).path) already exists.")
        }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(template(name).utf8).write(to: script, options: .withoutOverwriting)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        if parent != nil {
            try Data(card(name).utf8).write(to: folder.appending(path: "widget.json"), options: .withoutOverwriting)
            try Data(example(name).utf8).write(to: folder.appending(path: "example.json"), options: .withoutOverwriting)
        }
        return script
    }

    private static func title(_ name: String) -> String {
        let words = name.replacing("-", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    // MARK: Check

    /// The script a word stands for: a file, the folder of a widget, or the name of one of Nesos's folder.
    public static func script(named word: String) throws -> URL {
        let files = FileManager.default
        var isFolder: ObjCBool = false
        let url = URL(filePath: word)
        if files.fileExists(atPath: url.path, isDirectory: &isFolder) {
            guard isFolder.boolValue else { return url }
            let name = url.standardizedFileURL.lastPathComponent
            if let script = scripts(in: url).first(where: { $0.deletingPathExtension().lastPathComponent == name }) { return script }
            throw APIError("\(word) has no script named \(name).sh.")
        }
        if !word.contains("/"), let script = scripts(in: folder).first(where: {
            $0.lastPathComponent == word || $0.deletingPathExtension().lastPathComponent == word
        }) { return script }
        throw APIError("There is no widget at \(word).")
    }

    private static func scripts(in folder: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
            .filter { $0.pathExtension != "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    public struct Output: Sendable {
        public let data: Data
        public let errors: String
        public let status: Int32
        public let seconds: Double
    }

    public static func run(_ script: URL, _ arguments: [String] = [], timeout: Double = timeout) throws -> Output {
        let target = script.resolvingSymlinksInPath()
        guard FileManager.default.isExecutableFile(atPath: target.path) else {
            throw APIError("The script cannot run. Allow it with: chmod +x \(script.path)")
        }
        let process = Process(), output = Pipe(), errors = Pipe()
        process.executableURL = script
        process.arguments = arguments
        process.environment = environment(for: script)
        process.currentDirectoryURL = script.absoluteURL.deletingLastPathComponent()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = errors

        let start = ContinuousClock.now
        do { try process.run() } catch {
            let hasShebang = (try? Data(contentsOf: target))?.starts(with: Data("#!".utf8)) ?? false
            throw APIError(hasShebang ? "The script did not start: \(error.localizedDescription)" : "The first line must say what runs the script, such as #!/bin/bash")
        }
        let printed = Collected(output, limit: maximumOutput), complaints = Collected(errors, limit: 8192)
        // As in Nesos, the end is when nothing can print any more: a command left behind counts.
        let hasPrinted = printed.wait(timeout), isTooLong = printed.isFull
        let isOver = hasPrinted && !isTooLong && complaints.wait(max(timeout - seconds(since: start), 0))
        if !isOver || isTooLong {
            process.terminate()
            if !isTooLong { throw APIError("The script took more than \(Int(timeout.rounded(.up))) seconds, the most Nesos waits.") }
        }
        if isTooLong { throw APIError("The script printed more than 64 KB, the most Nesos reads.") }
        process.waitUntilExit()
        let status = process.terminationReason == .uncaughtSignal ? 128 + process.terminationStatus : process.terminationStatus
        return Output(data: printed.data, errors: String(decoding: complaints.data, as: UTF8.self), status: status, seconds: seconds(since: start))
    }

    private static func seconds(since start: ContinuousClock.Instant) -> Double { (ContinuousClock.now - start) / .seconds(1) }

    /// What the app would give it: no variable of the terminal, and the default answers of its card.
    static func environment(for script: URL) -> [String: String] {
        let mine = ProcessInfo.processInfo.environment
        var result = mine.filter { ["HOME", "USER", "LOGNAME", "SHELL", "TMPDIR", "SSH_AUTH_SOCK"].contains($0.key) || $0.key.hasPrefix("NESOS_") }
        result["PATH"] = (toolFolders + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":")
        result["NESOS_WIDGET"] = script.lastPathComponent
        let language = String((Locale.preferredLanguages.first ?? "en").prefix(2))
        result["NESOS_LANGUAGE"] = mine["NESOS_LANGUAGE"] ?? (["en", "de", "es", "fr", "it", "pt"].contains(language) ? language : "en")
        let card = (try? Data(contentsOf: script.deletingLastPathComponent().appending(path: "widget.json"))).flatMap { try? JSON(parsing: $0) }
        for option in card?["options"]?.array ?? [] {
            guard let id = option["id"]?.string, let answer = option["default"]?.string, result["NESOS_OPTION_\(id)"] == nil else { continue }
            result["NESOS_OPTION_\(id)"] = answer
        }
        return result
    }

    /// The sites on the card of a widget. Nil when it has none: a script of one's own needs no list.
    public static func contacts(of script: URL) -> Set<String>? {
        guard let data = try? Data(contentsOf: script.deletingLastPathComponent().appending(path: "widget.json")),
              let card = try? JSON(parsing: data) else { return nil }
        return Set((card["contacts"]?.array ?? []).compactMap(\.string).map { $0.lowercased() })
    }

    /// Reads a pipe to its end on its own thread, so that a full one never blocks the script.
    private final class Collected: Sendable {
        private let state = OSAllocatedUnfairLock(initialState: (data: Data(), isFull: false))
        private let end = DispatchSemaphore(value: 0)

        init(_ pipe: Pipe, limit: Int) {
            let handle = pipe.fileHandleForReading
            Thread.detachNewThread { [state, end] in
                while let chunk = try? handle.read(upToCount: 16384), !chunk.isEmpty {
                    let isFull = state.withLock { state in
                        if state.data.count + chunk.count > limit { state.isFull = true } else { state.data.append(chunk) }
                        return state.isFull
                    }
                    if isFull { break }
                }
                end.signal()
            }
        }

        var data: Data { state.withLock { $0.data } }
        var isFull: Bool { state.withLock { $0.isFull } }
        func wait(_ seconds: Double) -> Bool { end.wait(timeout: .now() + seconds) == .success }
    }

    // MARK: Templates

    private static func template(_ name: String) -> String {
        """
        #!/bin/bash
        # \(title(name)): say here what it shows, and which site it calls.
        # Print one JSON object, Nesos draws it. Every key: https://github.com/0xS4cha/nesos/blob/main/docs/widgets.md
        # Try it with: nesos widget check \(name)

        export LC_ALL=C

        # A button runs this script again, with its "action" as first argument.
        if [ "$1" = "open" ]; then
            open -a "Disk Utility"
        fi

        # In place of this, the numbers you care about.
        read -r used free <<< "$(df -g / | awk 'NR == 2 { print $2 - $4, $4 }')"

        cat <<JSON
        {
          "title": "\(title(name))",
          "icon": "internaldrive",
          "color": "mint",
          "value": "$free GB",
          "caption": "free on this Mac",
          "progress": $(awk "BEGIN { print $used / ($used + $free) }"),
          "rows": [
            { "icon": "chart.pie", "label": "Used", "value": "$used GB" }
          ],
          "buttons": [ { "title": "Disk Utility", "action": "open" } ],
          "refresh": 300
        }
        JSON

        """
    }

    private static func card(_ name: String) -> String {
        """
        {
          "name": "\(title(name).prefix(40))",
          "author": "your-github-name",
          "description": "What it shows, in one sentence.",
          "icon": "internaldrive",
          "color": "mint",
          "category": "Other",
          "requires": [],
          "contacts": []
        }

        """
    }

    private static func example(_ name: String) -> String {
        """
        {
          "title": "\(title(name))",
          "icon": "internaldrive",
          "color": "mint",
          "value": "120 GB",
          "caption": "free on this Mac",
          "progress": 0.76,
          "rows": [
            { "icon": "chart.pie", "label": "Used", "value": "380 GB" }
          ],
          "buttons": [ { "title": "Disk Utility", "action": "open" } ],
          "refresh": 300
        }

        """
    }
}
