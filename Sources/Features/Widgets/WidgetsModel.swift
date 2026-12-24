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
    /// How often a widget nobody can see runs, unless it asks for less.
    static let hiddenInterval = Duration.seconds(15 * 60)
    /// A countdown that ends does not run the script more often than this.
    static let shortestInterval = Duration.seconds(5)

    let folder: URL
    private(set) var scripts: [WidgetScript] = []
    private(set) var states: [String: State] = [:]
    private(set) var active: Set<String>

    /// What is remembered about widgets from the gallery, by file name.
    struct Library: Codable, Equatable {
        /// The card of the version installed, for its options.
        var cards: [String: GalleryWidget] = [:]
        /// The user's answers, by option. Those left at their default are not kept.
        var answers: [String: [String: String]] = [:]
    }

    let gallery = WidgetGallery()
    let images = WidgetImages()
    private(set) var listed: [GalleryWidget]?
    private(set) var library: Library
    /// The fingerprint of each script installed from the gallery, by file name.
    private(set) var installed: [String: String]

    /// The widget whose value stays in the closed island.
    private(set) var pinned: String?
    /// The widgets that are also on the desktop.
    let desktop: DesktopBoard
    @ObservationIgnored private let savePinned: (String?) -> Void

    /// Read once from the keychain, by account.
    private var secrets: [String: String] = [:]
    /// Filled while views are drawn, so it must not make them draw again.
    private final class Cache { var secrets: [String: String] = [:] }
    @ObservationIgnored private let cache = Cache()
    @ObservationIgnored private let secretStore: any SecretStore
    @ObservationIgnored private let save: ([String]) -> Void
    /// The end of the last run of each script.
    @ObservationIgnored private var ran: [String: (instant: ContinuousClock.Instant, date: Date)] = [:]
    /// How many views show each widget.
    @ObservationIgnored private var watchers: [String: Int] = [:]

    /// The widgets whose alerts the user turned off.
    private(set) var muted: Set<String>
    @ObservationIgnored private var alerts: [String: AlertMemory]
    @ObservationIgnored private let saveMuted: ([String]) -> Void
    @ObservationIgnored private let saveAlerts: ([String: AlertMemory]) -> Void
    @ObservationIgnored var announce: ([WidgetAlert], WidgetScript, WidgetContent) -> Void = { _, _, _ in }
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    /// What the user asked for while the script was running, in order.
    @ObservationIgnored private var waiting: [String: [[String]]] = [:]

    @ObservationIgnored private var reruns: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private let saveInstalled: ([String: String]) -> Void
    @ObservationIgnored private let saveLibrary: (Library) -> Void

    init(
        folder: URL, active: [String], pinned: String? = nil, installed: [String: String] = [:], library: Library = Library(),
        desktop: DesktopBoard = DesktopBoard(), secretStore: any SecretStore = KeychainStore(),
        muted: [String] = [], alerts: [String: AlertMemory] = [:],
        saveMuted: @escaping ([String]) -> Void = { _ in }, saveAlerts: @escaping ([String: AlertMemory]) -> Void = { _ in },
        savePinned: @escaping (String?) -> Void = { _ in },
        saveInstalled: @escaping ([String: String]) -> Void = { _ in }, saveLibrary: @escaping (Library) -> Void = { _ in },
        save: @escaping ([String]) -> Void
    ) {
        self.desktop = desktop
        self.pinned = pinned
        self.savePinned = savePinned
        self.muted = Set(muted)
        self.alerts = alerts
        self.saveMuted = saveMuted
        self.saveAlerts = saveAlerts
        self.installed = installed
        self.library = library
        self.secretStore = secretStore
        self.saveLibrary = saveLibrary
        self.saveInstalled = saveInstalled
        self.folder = folder
        self.active = Set(active)
        self.save = save
    }

    var pages: [WidgetScript] {
        Array(scripts.filter { active.contains($0.id) && $0.isExecutable }.prefix(Self.maximumActive))
    }

    var canTurnOnMore: Bool { pages.count < Self.maximumActive }

    /// Only one at a time: there is no room for more beside the notch.
    func setPinned(_ id: String?) {
        guard id != pinned else { return }
        pinned = id
        savePinned(id)
    }

    /// Nil when the pinned widget is off.
    var pin: WidgetPin? {
        guard let pinned, let script = pages.first(where: { $0.id == pinned }) else { return nil }
        let state = states[pinned]
        return WidgetPin(
            file: pinned, name: library.cards[pinned]?.card().name ?? script.name,
            content: state?.content, hasFailed: state?.failure != nil
        )
    }

    func setActive(_ id: String, _ isActive: Bool) {
        if isActive {
            active.insert(id)
            ran[id] = nil
        } else {
            active.remove(id)
            forget(id)
            if alerts.removeValue(forKey: id) != nil { saveAlerts(alerts) }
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
        for script in pages where isDue(script.id) { run(script) }
    }

    func isDue(_ id: String, at now: ContinuousClock.Instant = .now, date: Date = .now) -> Bool {
        guard let ran = ran[id] else { return true }
        let content = states[id]?.content
        let interval = content?.interval ?? .seconds(60)
        let elapsed = now - ran.instant
        if elapsed >= (keepsRhythm(id) ? interval : max(interval, Self.hiddenInterval)) { return true }
        return elapsed >= Self.shortestInterval && content?.ends.contains { $0 > ran.date && $0 <= date } == true
    }

    /// Whether someone can see the widget or waits for its alerts. The user's own scripts always keep it: what
    /// they do besides printing is unknown.
    private func keepsRhythm(_ id: String) -> Bool {
        let content = states[id]?.content
        return watchers[id] != nil || pinned == id || desktop.place(of: id) != nil || installed[id] == nil
            || content?.background == true || (content?.alerts != nil && !muted.contains(id))
    }

    /// A view shows the widget. An old value is replaced at once.
    func watch(_ id: String) {
        watchers[id, default: 0] += 1
        if !ScreenLock.isLocked, let script = pages.first(where: { $0.id == id }), isDue(id) { run(script) }
    }

    func unwatch(_ id: String) {
        guard let count = watchers[id] else { return }
        watchers[id] = count > 1 ? count - 1 : nil
    }

    func setMuted(_ id: String, _ isMuted: Bool) {
        if isMuted { muted.insert(id) } else { muted.remove(id) }
        saveMuted(muted.sorted())
    }

    private func notice(_ content: WidgetContent, from script: WidgetScript) {
        let current = content.alerts ?? []
        let old = alerts[script.id]
        var memory = old ?? AlertMemory(knowing: current)
        let news = memory.take(current, isMuted: muted.contains(script.id))
        if memory != old {
            alerts[script.id] = memory
            saveAlerts(alerts)
        }
        if !news.isEmpty { announce(news, script, content) }
    }

    func run(_ script: WidgetScript, action: String, text: String? = nil) {
        run(script, [action] + (text.map { [String($0.prefix(WidgetContent.Input.maximumLength))] } ?? []))
    }

    func run(_ script: WidgetScript, _ arguments: [String] = []) {
        guard tasks[script.id] == nil else {
            // A refresh can be skipped, not what the user did.
            if !arguments.isEmpty { waiting[script.id, default: []].append(arguments) }
            return
        }
        states[script.id, default: State()].isRunning = true
        tasks[script.id] = Task {
            let result = await Self.execute(script, arguments, options: environment(of: script.id))
            guard !Task.isCancelled else { return }
            tasks[script.id] = nil
            var state = State(content: states[script.id]?.content)
            switch result {
            case .success(let content): state.content = content
            case .failure(let failure): state.failure = failure
            }
            if states[script.id] != state { states[script.id] = state }
            ran[script.id] = (.now, .now)
            if case .success(let content) = result { notice(content, from: script) }
            if let next = waiting[script.id]?.first {
                waiting[script.id]?.removeFirst()
                run(script, next)
            }
        }
    }

    func stop() {
        scripts.forEach { forget($0.id) }
        images.clear()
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

    enum Standing { case none, current, outdated, edited }

    func standing(of widget: GalleryWidget) -> Standing {
        guard let known = installed[widget.file], scripts.contains(where: { $0.id == widget.file }) else { return .none }
        let actual = (try? Data(contentsOf: folder.appending(path: widget.file))).map(WidgetGallery.hash)
        if known == widget.sha256 { return .current }
        return actual == known ? .outdated : .edited
    }

    func source(of file: String) -> String? {
        try? String(contentsOf: folder.appending(path: file), encoding: .utf8)
    }

    // MARK: Gallery

    func loadGallery() async throws(GalleryFailure) {
        let widgets = try await gallery.list()
        listed = widgets
        // Installed before Nesos kept the cards, or its texts were corrected since.
        for widget in widgets where installed[widget.file] == widget.sha256 { library.cards[widget.file] = widget }
        saveLibrary(library)
    }

    /// The file of a widget of the gallery. One already installed is known without the list.
    func file(ofWidget id: String) -> String? {
        listed?.first { $0.id == id }?.file ?? library.cards.first { $0.value.id == id && installed[$0.key] != nil }?.key
    }

    /// A widget of the gallery gets images from the sites on its card only, even once its script was edited.
    func imageSource(of file: String) -> WidgetImageSource {
        let hosts = library.cards[file].map { Set(($0.contacts ?? []).map { $0.lowercased() }) }
        return WidgetImageSource(store: images, hosts: hosts ?? (installed[file] == nil ? nil : []))
    }

    func options(of file: String) -> [WidgetOption] { library.cards[file]?.options ?? [] }

    func answer(_ option: WidgetOption, of file: String) -> String {
        guard option.type == .secret else { return library.answers[file]?[option.id] ?? option.default }
        let account = Self.account(option, of: file)
        if let known = secrets[account] ?? cache.secrets[account] { return known }
        let secret = secretStore.read(account) ?? ""
        cache.secrets[account] = secret
        return secret
    }

    private static func account(_ option: WidgetOption, of file: String) -> String { "\(file)/\(option.id)" }

    /// Saves at once, and shows the result as soon as the typing stops.
    func setAnswer(_ value: String?, to option: WidgetOption, of file: String) {
        let clean = value.map(option.clean)
        guard clean ?? option.default != answer(option, of: file) else { return }
        if option.type == .secret {
            let account = Self.account(option, of: file)
            secrets[account] = clean ?? ""
            secretStore.write(clean, for: account)
        } else {
            library.answers[file, default: [:]][option.id] = clean == option.default ? nil : clean
            saveLibrary(library)
        }
        reruns[file]?.cancel()
        reruns[file] = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, let script = pages.first(where: { $0.id == file }) else { return }
            tasks.removeValue(forKey: file)?.cancel()
            run(script)
        }
    }

    private func environment(of file: String) -> [String: String] {
        Dictionary(options(of: file).map { ($0.variable, answer($0, of: file)) }) { first, _ in first }
    }

    /// Moves the script to the Trash and forgets everything about it.
    @discardableResult
    func remove(_ file: String) throws -> URL? {
        var trashed: NSURL?
        try FileManager.default.trashItem(at: folder.appending(path: file), resultingItemURL: &trashed)
        setActive(file, false)
        if pinned == file { setPinned(nil) }
        if muted.contains(file) { setMuted(file, false) }
        desktop.remove(file)
        for option in options(of: file) where option.type == .secret {
            let account = Self.account(option, of: file)
            secrets[account] = nil
            cache.secrets[account] = nil
            secretStore.write(nil, for: account)
        }
        reruns.removeValue(forKey: file)?.cancel()
        installed[file] = nil
        library.cards[file] = nil
        library.answers[file] = nil
        saveInstalled(installed)
        saveLibrary(library)
        scan()
        return trashed as URL?
    }

    /// A new widget is on at once, unless too many already are. An update leaves it as it was.
    func install(_ widget: GalleryWidget, script: Data) throws {
        guard widget.isSafe, WidgetGallery.hash(script) == widget.sha256 else { throw GalleryFailure.changed }
        let files = FileManager.default
        let file = folder.appending(path: widget.file)
        let isNew = standing(of: widget) == .none
        if isNew, files.fileExists(atPath: file.path) { throw GalleryFailure.nameTaken(widget.file) }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try script.write(to: file, options: .atomic)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        installed[widget.file] = widget.sha256
        library.cards[widget.file] = widget
        saveInstalled(installed)
        saveLibrary(library)
        if isNew {
            setActive(widget.file, false)
            if canTurnOnMore { setActive(widget.file, true) }
        }
        scan()
    }

    func openFolder() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    private func forget(_ id: String) {
        tasks.removeValue(forKey: id)?.cancel()
        states[id] = nil
        waiting[id] = nil
        ran[id] = nil
    }

    nonisolated static func execute(
        _ script: WidgetScript, _ arguments: [String] = [], options: [String: String] = [:]
    ) async -> Result<WidgetContent, WidgetFailure> {
        do {
            let output = try await CommandRunner.run(
                script.url, arguments,
                environment: CommandRunner.environment(
                    adding: options.merging(["NESOS_WIDGET": script.id, "NESOS_LANGUAGE": GalleryWidget.language]) { $1 }
                ),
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
