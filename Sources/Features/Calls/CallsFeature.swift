import AppKit
import ApplicationServices
import NesosKit
import SwiftUI

public final class CallsFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "calls",
        name: "Calls",
        systemImage: "phone.fill",
        summary: "While a call is on: its duration, microphone and camera, and a mute button.",
        category: .communication,
        tint: .green,
        enabledByDefault: true
    )

    static let onlyCallApps = Setting.feature("calls", "onlyCallApps", default: true)

    private let model = CallModel()
    private var context: IslandContext?

    public init() {}

    public func makeSettingsView() -> AnyView? {
        AnyView(CallSettings())
    }

    public var commands: [FeatureCommand] {
        [FeatureCommand(id: "calls.mute", title: String(localized: "Mute or unmute the microphone"), systemImage: "mic.slash.fill") { [weak self] in
            self?.muteFromKeyboard()
        }]
    }

    private func muteFromKeyboard() {
        model.refresh()
        model.toggleMute()
        context?.present(.microphone(isMuted: model.isMuted, worked: model.canMute))
    }

    public var permissions: [Permission] {
        [Permission(
            id: "accessibility",
            title: "Accessibility",
            reason: "To catch the volume and brightness keys, and to mute calls from the call app itself.",
            systemImage: "accessibility",
            isGranted: { AXIsProcessTrusted() },
            request: { Permission.requestAccessibility() }
        )]
    }

    public func makeLockItems() -> [LockItem] {
        guard let since = model.shownSince else { return [] }
        return [LockItem(id: descriptor.id, rank: .call, title: model.appName) {
            CallIcon(model: model).frame(width: 34, height: 34)
        } card: { [model] in
            HStack(spacing: 14) {
                CallIcon(model: model).frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: model.appName).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    ElapsedText(since: since).font(.system(size: 13, weight: .medium)).foregroundStyle(.green)
                }
                Spacer(minLength: 0)
                LockButton(
                    systemImage: model.isMuted ? "mic.slash.fill" : "mic.fill", help: model.isMuted ? "Unmute" : "Mute",
                    tint: model.isMuted ? .red : nil, action: model.toggleMute
                )
                .disabled(!model.canMute)
            }
        }]
    }

    public func run(in context: IslandContext) async {
        self.context = context
        var activeSince: Date?
        var stableTicks = 0
        while !Task.isCancelled {
            let state = CallMonitor.state()
            // Looking through the running apps is slow, and useless while nothing listens.
            let app = state.microphoneInUse ? CallMonitor.callApp() : nil
            let inCall = state.microphoneInUse && (app != nil || !Self.onlyCallApps.value)
            stableTicks = inCall ? stableTicks + 1 : 0

            if stableTicks >= 2 {
                if activeSince == nil {
                    activeSince = .now
                    Feedback.play(.alert)
                }
                if model.update(state: state, app: app, since: activeSince!) {
                    context.present(.call(model))
                }
            } else if !inCall, activeSince != nil {
                activeSince = nil
                model.end()
                context.dismissAll()
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}

@MainActor
@Observable
final class CallModel {
    private(set) var state = CallMonitor.State(microphoneInUse: false, cameraInUse: false, isMuted: false)
    private(set) var app: NSRunningApplication?
    private(set) var since = Date.now
    /// Nil outside a call.
    private(set) var shownSince: Date?
    private(set) var canMute = true
    private(set) var isMutedInApp = false

    var isMuted: Bool { state.isMuted || isMutedInApp }

    func update(state: CallMonitor.State, app: NSRunningApplication?, since: Date) -> Bool {
        let isNew = self.since != since || self.app?.processIdentifier != app?.processIdentifier
        if self.state != state { self.state = state }
        self.app = app
        self.since = since
        if shownSince != since { shownSince = since }
        return isNew
    }

    /// Outside a call nothing keeps the state up to date.
    func refresh() {
        state = CallMonitor.state()
    }

    func end() {
        shownSince = nil
        app = nil
        isMutedInApp = false
    }

    func toggleMute() {
        Feedback.play(.tick)
        if let app, !state.isMuted, CallMonitor.canMuteInApp(app), CallMonitor.toggleMuteInApp(app) {
            isMutedInApp.toggle()
            canMute = true
            return
        }
        let muted = !state.isMuted
        canMute = CallMonitor.setMuted(muted)
        if canMute { state.isMuted = muted }
    }

    func showApp() {
        app?.activate()
    }

    var appName: String {
        app?.localizedName ?? String(localized: "Call")
    }
}

private extension IslandActivity {
    static func microphone(isMuted: Bool, worked: Bool) -> Self {
        let tint: Color = !worked ? .orange : isMuted ? .red : .green
        return IslandActivity(key: "microphone", priority: .critical, lifetime: .transient(.seconds(2)), accent: tint, compactWidth: 100) {
            Image(systemName: isMuted ? "mic.slash.fill" : "mic.fill").foregroundStyle(tint)
        } trailing: {
            Text(!worked ? "Can't mute" : isMuted ? "Muted" : "Unmuted")
        }
    }

    static func call(_ model: CallModel) -> Self {
        IslandActivity(key: "call", priority: .high, accent: .green, compactWidth: 64) {
            CallBadge(model: model)
        } trailing: {
            ElapsedText(since: model.since)
        } expanded: {
            CallPage(model: model)
        }
        .hero("call.icon") { _ in CallIcon(model: model) }
        .peek { Text(verbatim: model.appName) }
    }
}

private struct CallIcon: View {
    let model: CallModel

    var body: some View {
        if let icon = model.app?.icon {
            Image(nsImage: icon).resizable()
        } else {
            Image(systemName: "phone.circle.fill").resizable().foregroundStyle(.green)
        }
    }
}

private struct CallBadge: View {
    let model: CallModel

    var body: some View {
        HStack(spacing: 5) {
            CallIcon(model: model).frame(width: 18, height: 18).islandHero("call.icon")
            Image(systemName: model.isMuted ? "mic.slash.fill" : "mic.fill")
                .font(.system(size: 10))
                .foregroundStyle(model.isMuted ? .red : .green)
                .symbolEffect(.pulse, options: .repeating, isActive: !model.isMuted)
        }
    }
}

private struct CallPage: View {
    let model: CallModel

    var body: some View {
        HStack(spacing: 16) {
            Button(action: model.showApp) {
                CallIcon(model: model).frame(width: 54, height: 54).islandHero("call.icon")
            }
            .buttonStyle(.plain)
            .help("Show the call")
            VStack(alignment: .leading, spacing: 4) {
                Text(model.appName).font(.system(size: 16, weight: .semibold))
                Text(model.since, style: .timer)
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.green)
                HStack(spacing: 10) {
                    Indicator(systemImage: "mic.fill", isOn: model.state.microphoneInUse && !model.isMuted)
                    Indicator(systemImage: "video.fill", isOn: model.state.cameraInUse)
                }
            }
            Spacer()
            Button(action: model.toggleMute) {
                Image(systemName: model.isMuted ? "mic.slash.fill" : "mic.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(model.isMuted ? .white : .black)
                    .frame(width: 52, height: 52)
                    .background(model.isMuted ? Color.red : Color.white, in: .circle)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .disabled(!model.canMute)
            .help(model.canMute ? (model.isMuted ? "Unmute" : "Mute") : "This microphone cannot be muted from here")
        }
        .frame(maxHeight: .infinity)
    }
}

private struct Indicator: View {
    let systemImage: String
    let isOn: Bool

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 11))
            .foregroundStyle(isOn ? .green : .secondary)
            .opacity(isOn ? 1 : 0.5)
    }
}

private struct CallSettings: View {
    @AppStorage(CallsFeature.onlyCallApps.key) private var only = CallsFeature.onlyCallApps.defaultValue

    var body: some View {
        Toggle(isOn: $only) {
            Text("Only with a call app open")
            Text("Off: any use of the microphone counts as a call, such as a call in a browser.")
        }
    }
}
