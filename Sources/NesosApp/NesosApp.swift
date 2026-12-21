import AppKit
import NesosKit
import NesosUI
import SwiftUI

@main
struct NesosApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Nesos", systemImage: "capsule.fill", isInserted: Bindable(appDelegate.menuBar).isShown) {
            MenuContent()
        }
        Settings {
            SettingsView(host: appDelegate.host, controller: appDelegate.controller)
        }
    }
}

private struct MenuContent: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Settings…") {
            NSApplication.shared.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Button("Welcome…") {
            (NSApplication.shared.delegate as? AppDelegate)?.showOnboarding()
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
    private lazy var window = IslandWindowController(controller: controller, host: host)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        window.show()
        host.startEnabled()
        if ProcessInfo.processInfo.environment["NESOS_EXPANDED"] != nil {
            controller.expand()
        }
        if IslandSettings.onboardingRevision.value < OnboardingView.revision {
            showOnboarding()
        }
    }

    private var onboardingWindow: NSWindow?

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
        NSApplication.shared.activate()
        if !NSApplication.shared.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) {
            showOnboarding()
        }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        host.stopAll()
        window.hide()
    }
}
