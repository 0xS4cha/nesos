import AppKit
import NesosKit
import SwiftUI

public final class LockScreenFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "lockScreen",
        name: "Lock Screen",
        systemImage: "lock.fill",
        summary: "Your music, timer or next event while the Mac is locked, and a lock that opens in the notch.",
        category: .system,
        tint: .gray,
        enabledByDefault: true
    )

    static let playsSound = Setting.feature("lockScreen", "sound", default: false)

    public init() {}

    public var settingsTexts: [LocalizedStringResource] {
        ["Play a sound when unlocking", "Show a card on the lock screen", "Show the title of the event", "Pinned widget"]
    }

    public func makeSettingsView() -> AnyView? {
        AnyView(LockSettings())
    }

    public func run(in context: IslandContext) async {
        let center = DistributedNotificationCenter.default()
        let events = AsyncStream<Bool> { continuation in
            let tokens = [
                center.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in
                    continuation.yield(true)
                },
                center.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
                    continuation.yield(false)
                },
            ]
            nonisolated(unsafe) let observers = tokens
            continuation.onTermination = { _ in observers.forEach(center.removeObserver) }
        }
        for await locked in events {
            if locked {
                context.dismissAll()
            } else {
                context.present(.unlocked)
                if Self.playsSound.value { NSSound(named: "Pop")?.play() }
            }
        }
    }
}

private extension IslandActivity {
    static let unlocked = IslandActivity(
        key: "unlock",
        priority: .critical,
        lifetime: .transient(.seconds(1.6))
    ) {
        UnlockingLock()
    } trailing: {
        EmptyView()
    }
}

private struct UnlockingLock: View {
    @State private var isOpen = false

    var body: some View {
        Image(systemName: isOpen ? "lock.open.fill" : "lock.fill")
            .contentTransition(.symbolEffect(.replace))
            .foregroundStyle(.white)
            .task {
                try? await Task.sleep(for: .milliseconds(350))
                isOpen = true
            }
    }
}

private struct LockSettings: View {
    @AppStorage(LockScreenFeature.playsSound.key) private var sound = LockScreenFeature.playsSound.defaultValue
    @AppStorage(IslandSettings.showsOnLockScreen.key) private var isOn = IslandSettings.showsOnLockScreen.defaultValue
    @AppStorage(IslandSettings.hiddenOnLockScreen.key) private var hidden = IslandSettings.hiddenOnLockScreen.defaultValue
    @AppStorage(IslandSettings.showsEventTitlesWhenLocked.key) private var titles = IslandSettings.showsEventTitlesWhenLocked.defaultValue

    var body: some View {
        Toggle("Play a sound when unlocking", isOn: $sound).findable("Play a sound when unlocking")
        Toggle(isOn: $isOn) {
            Text("Show a card on the lock screen")
            Text("Above your password. Anyone in front of your Mac can see it. Messages, coding agents and builds never show.")
        }
        .findable("Show a card on the lock screen")
        if isOn {
            Toggle("Music", isOn: shows("nowplaying"))
            Toggle("Timer", isOn: shows("timer"))
            Toggle("Calls", isOn: shows("calls"))
            Toggle("Next event", isOn: shows("calendar"))
            if shows("calendar").wrappedValue {
                Toggle("Show the title of the event", isOn: $titles).findable("Show the title of the event")
            }
            Toggle("Pinned widget", isOn: shows("widgets")).findable("Pinned widget")
        }
    }

    private func shows(_ feature: String) -> Binding<Bool> {
        let off = hidden.split(separator: ",").map(String.init)
        return Binding { !off.contains(feature) } set: { isOn in
            hidden = (off.filter { $0 != feature } + (isOn ? [] : [feature])).joined(separator: ",")
        }
    }
}
