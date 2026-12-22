import AppKit
import NesosKit
import SwiftUI

public final class LockScreenFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "lockScreen",
        name: "Unlock",
        systemImage: "lock.open.fill",
        summary: "A lock that opens in the notch when you unlock your Mac.",
        category: .system,
        tint: .gray,
        enabledByDefault: true
    )

    static let playsSound = Setting.feature("lockScreen", "sound", default: false)

    public init() {}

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
    @AppStorage(IslandSettings.showsOnLockScreen.key) private var onLockScreen = IslandSettings.showsOnLockScreen.defaultValue

    var body: some View {
        Toggle("Play a sound", isOn: $sound)
        Toggle(isOn: $onLockScreen) {
            Text("Show the live activity on the lock screen")
            Text("The player, a timer or a call stay within reach while the Mac is locked.")
        }
    }
}
