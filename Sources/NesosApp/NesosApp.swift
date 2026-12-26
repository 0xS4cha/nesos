import AppKit
import NesosKit
import NesosSystem
import NesosUI
import SwiftUI

@main
struct NesosApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private static let mark = NesosMark.template(width: 18)

    var body: some Scene {
        MenuBarExtra(isInserted: Bindable(appDelegate.menuBar).isShown) {
            MenuContent(appDelegate: appDelegate)
        } label: {
            Image(nsImage: Self.mark).accessibilityLabel(Text(verbatim: "Nesos"))
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { appDelegate.showSettings() }
                    .keyboardShortcut(",")
            }
        }
    }
}

private struct MenuContent: View {
    let appDelegate: AppDelegate

    var body: some View {
        if appDelegate.profiles.profiles.count > 1 {
            Picker("Profile", selection: Binding { appDelegate.profiles.activeID } set: { appDelegate.profiles.activate($0) }) {
                ForEach(appDelegate.profiles.profiles) { profile in
                    Label { Text(verbatim: profile.name) } icon: { Image(systemName: profile.symbol) }.tag(profile.id)
                }
            }
            Divider()
        }
        Button("Settings…") {
            appDelegate.showSettings()
        }
        .keyboardShortcut(",")
        Button("Welcome…") {
            appDelegate.showOnboarding()
        }
        Divider()
        Button("Quit Nesos") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}

@Observable
final class MenuBarState {
    var isShown = IslandSettings.showsMenuBarIcon.value {
        didSet {
            if IslandSettings.showsMenuBarIcon.value != isShown { IslandSettings.showsMenuBarIcon.value = isShown }
        }
    }
    @ObservationIgnored private var observer: (any NSObjectProtocol)?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                let shown = IslandSettings.showsMenuBarIcon.value
                if self?.isShown != shown { self?.isShown = shown }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let menuBar = MenuBarState()
    let controller = IslandController(hoverInDelay: .milliseconds(IslandSettings.hoverDelayMilliseconds.value))
    private(set) lazy var host = FeatureHost(sink: controller, features: FeatureCatalog.makeAll())
    private(set) lazy var profiles = ProfileStore(host: host)
    private lazy var shortcuts = ShortcutCenter(controller: controller, host: host, profiles: profiles)
    private var focusWatch: Task<Void, Never>?
    private var profileWatch: Task<Void, Never>?
    /// Nil until macOS has said which Focus is on, if any.
    private var focus: String??
    private lazy var window = IslandWindowController(controller: controller, host: host)

    func applicationDidFinishLaunching(_ notification: Notification) {
        WebCache.turnOff()
        NSApplication.shared.setActivationPolicy(.accessory)
        window.show()
        host.showSettings = { [weak self] in self?.showSettings() }
        host.startEnabled()
        shortcuts.start()
        profiles.didSwitch = { [controller] in controller.present(.profile($0), from: "profiles") }
        focusWatch = Task { await followFocus() }
        profileWatch = Task { await followConditions() }
        if ProcessInfo.processInfo.environment["NESOS_EXPANDED"] != nil {
            controller.expand()
        }
        if ProcessInfo.processInfo.environment["NESOS_SETTINGS"] != nil {
            showSettings()
        }
        if IslandSettings.onboardingRevision.value < OnboardingView.revision || ProcessInfo.processInfo.environment["NESOS_WELCOME"] != nil {
            showOnboarding()
        }
        isReady = true
        if let link { host.open(link) }
        link = nil
    }

    /// A link that starts Nesos arrives before it is ready.
    private var isReady = false
    private var link: NesosLink?

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let asked = urls.lazy.compactMap(NesosLink.init).first else { return }
        if isReady { host.open(asked) } else { link = asked }
    }

    private func followFocus() async {
        while !Task.isCancelled {
            if profiles.usesFocus, FocusMonitor.isReadable {
                for await mode in FocusMonitor.updates() {
                    focus = .some(mode?.identifier)
                    followNow(hasExternalDisplay: ExternalDisplay.isConnected)
                }
            }
            focus = nil
            try? await Task.sleep(for: .seconds(5))
        }
    }

    /// The hours and the displays. A display that comes and goes, as when the Mac wakes up, must stay a moment to count.
    private func followConditions() async {
        var hadDisplay = ExternalDisplay.isConnected
        while !Task.isCancelled {
            let hasDisplay = ExternalDisplay.isConnected
            if hasDisplay == hadDisplay { followNow(hasExternalDisplay: hasDisplay) }
            hadDisplay = hasDisplay
            try? await Task.sleep(for: .seconds(2))
        }
    }

    private func followNow(hasExternalDisplay: Bool) {
        // Without the Focus it waits for, a profile would leave at each start, then come back.
        if profiles.usesFocus, FocusMonitor.isReadable, focus == nil { return }
        profiles.follow(ProfileConditions(focus: focus ?? nil, hasExternalDisplay: hasExternalDisplay))
    }

    private var onboardingWindow: NSWindow?
    private var settingsWindow: NSWindow?

    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(
                contentViewController: NSHostingController(rootView: SettingsView(
                    host: host, controller: controller, profiles: profiles, shortcuts: shortcuts
                ))
            )
            window.title = String(localized: "Nesos Settings")
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.toolbarStyle = .unified
            window.isReleasedWhenClosed = false
            window.setFrameAutosaveName("NesosSettings")
            window.center()
            settingsWindow = window
        }
        NSApplication.shared.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
        settingsWindow?.orderFrontRegardless()
    }

    func showOnboarding() {
        if onboardingWindow == nil {
            let window = NSWindow(
                contentViewController: NSHostingController(rootView: OnboardingView(host: host) { [weak self] in
                    IslandSettings.onboardingRevision.value = OnboardingView.revision
                    self?.onboardingWindow?.close()
                })
            )
            window.title = String(localized: "Welcome to Nesos")
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.center()
            onboardingWindow = window
        }
        NSApplication.shared.activate()
        onboardingWindow?.makeKeyAndOrderFront(nil)
        onboardingWindow?.orderFrontRegardless()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        focusWatch?.cancel()
        profileWatch?.cancel()
        host.stopAll()
        window.hide()
    }
}

private extension IslandActivity {
    static func profile(_ profile: Profile) -> Self {
        IslandActivity(key: "switch", priority: .critical, lifetime: .transient(.seconds(2)), accent: .green, compactWidth: 120) {
            Image(systemName: profile.symbol).foregroundStyle(.green)
        } trailing: {
            Text(verbatim: profile.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}
