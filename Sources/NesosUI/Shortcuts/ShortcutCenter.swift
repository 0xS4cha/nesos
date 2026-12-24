import AppKit
import Carbon.HIToolbox
import NesosKit
import NesosSystem

/// Runs the island from the keyboard, anywhere in macOS.
@MainActor
@Observable
public final class ShortcutCenter {
    static let setting = Setting(key: "shortcuts", default: [String: String]())

    static var suggested: [String: KeyCombo] {
        let modifiers: NSEvent.ModifierFlags = [.control, .option, .command]
        let letters = [
            "island.open": "N", "profiles.next": "P", "timer.toggle": "T", "calls.mute": "M", "toolbox.awake": "K", "toolbox.colour": "C",
        ]
        var result = letters.compactMapValues { KeyCombo(letter: $0, modifiers: modifiers) }
        result["island.next"] = KeyCombo(code: kVK_RightArrow, modifiers: modifiers)
        result["island.previous"] = KeyCombo(code: kVK_LeftArrow, modifiers: modifiers)
        return result
    }

    private(set) var combos: [String: KeyCombo]
    /// Shortcuts another app already holds.
    private(set) var refused: Set<String> = []

    @ObservationIgnored private let controller: IslandController
    @ObservationIgnored private let host: FeatureHost
    @ObservationIgnored private let profiles: ProfileStore
    @ObservationIgnored private var keys: [String: HotKey] = [:]
    @ObservationIgnored private var navigation: [HotKey] = []
    @ObservationIgnored private var watch: Task<Void, Never>?
    @ObservationIgnored private var lastKey = ContinuousClock.now

    static let idleTime = Duration.seconds(10)

    public init(controller: IslandController, host: FeatureHost, profiles: ProfileStore) {
        self.controller = controller
        self.host = host
        self.profiles = profiles
        combos = Self.setting.value.compactMapValues { KeyCombo($0) }
    }

    var builtIn: [FeatureCommand] {
        [
            FeatureCommand(id: "island.open", title: String(localized: "Open or close the island"), systemImage: "capsule.fill") { [weak self] in
                self?.toggleIsland()
            },
            FeatureCommand(id: "island.next", title: String(localized: "Next page"), systemImage: "chevron.right") { [weak self] in
                self?.move(1)
            },
            FeatureCommand(id: "island.previous", title: String(localized: "Previous page"), systemImage: "chevron.left") { [weak self] in
                self?.move(-1)
            },
            FeatureCommand(id: "profiles.next", title: String(localized: "Next profile"), systemImage: "person.2.fill") { [weak self] in
                self?.profiles.activateNext()
            },
        ]
    }

    /// Commands of features that are off stay listed, so their shortcut can be set or removed.
    var fromFeatures: [FeatureCommand] { host.features.flatMap(\.commands) }

    func isOn(_ id: String) -> Bool {
        builtIn.contains { $0.id == id } || host.commands.contains { $0.id == id }
    }

    public func start() {
        keys = [:]
        var failed: Set<String> = []
        for (id, combo) in combos {
            let key = HotKey(combo) { [weak self] in self?.run(id) }
            if let key { keys[id] = key } else { failed.insert(id) }
        }
        if refused != failed { refused = failed }
    }

    /// Lets a shortcut being typed in Settings reach the window.
    func pause() { keys = [:] }

    func set(_ combo: KeyCombo?, for id: String) {
        if let combo { combos = combos.filter { $0.value != combo } }
        combos[id] = combo
        save()
    }

    func useSuggested() {
        for (id, combo) in Self.suggested where combos[id] == nil && !combos.values.contains(combo) { combos[id] = combo }
        save()
    }

    func removeAll() {
        combos = [:]
        save()
    }

    private func save() {
        Self.setting.value = combos.mapValues(\.text)
        start()
    }

    func run(_ id: String) {
        guard !ScreenLock.isLocked else { return }
        (builtIn + host.commands).first { $0.id == id }?.perform()
    }

    private func toggleIsland() {
        if controller.isExpanded { controller.collapse() } else { open() }
    }

    private func open() {
        controller.expand()
        guard controller.isExpanded else { return }
        lastKey = .now
        // Arrows and Escape belong to the island only until it closes.
        navigation = [
            (kVK_LeftArrow, { [weak self] in self?.move(-1) }),
            (kVK_RightArrow, { [weak self] in self?.move(1) }),
            (kVK_Escape, { [weak self] in self?.controller.collapse() }),
        ].compactMap { (code: Int, action: @escaping () -> Void) in HotKey(KeyCombo(code: code), action: action) }
        watch?.cancel()
        watch = Task { [weak self] in
            while !Task.isCancelled, let self, self.controller.isExpanded {
                // The arrows and Escape are for the text field, once someone types in it.
                if self.controller.isTyping { self.navigation = [] }
                if ContinuousClock.now - self.lastKey > Self.idleTime {
                    self.navigation = []
                    self.controller.collapseIfIdle()
                }
                try? await Task.sleep(for: .milliseconds(150))
            }
            if !Task.isCancelled { self?.navigation = [] }
        }
    }

    private func move(_ pages: Int) {
        lastKey = .now
        if controller.isExpanded { controller.movePage(by: pages) } else { open() }
    }
}
