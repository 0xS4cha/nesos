import AppKit
import NesosKit
import NesosSystem
import SwiftUI

public final class PrivacyFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "privacy",
        name: "Microphone & Camera",
        systemImage: "mic.fill",
        summary: "Shows when an app uses the microphone or the camera, and which app is listening.",
        category: .communication,
        tint: .orange
    )

    private let model = PrivacyModel()

    public init() {}

    public func run(in context: IslandContext) async {
        while !Task.isCancelled {
            let snapshot = await Task.detached { PrivacySnapshot.read() }.value
            if model.update(snapshot) {
                if snapshot.isActive {
                    context.present(.privacy(model))
                } else {
                    context.dismiss("privacy")
                }
            }
            try? await Task.sleep(for: .seconds(1))
        }
        model.end()
    }
}

nonisolated struct PrivacySnapshot: Equatable, Sendable {
    var microphone = false
    var camera = false
    var listeners: [pid_t] = []

    var isActive: Bool { microphone || camera }

    static func read() -> Self {
        let microphone = CaptureDevices.microphoneInUse
        return PrivacySnapshot(
            microphone: microphone,
            camera: CaptureDevices.cameraInUse,
            listeners: microphone ? CaptureDevices.audioProcesses().filter(\.isListening).map(\.responsiblePID) : []
        )
    }
}

@MainActor
@Observable
final class PrivacyModel {
    private(set) var snapshot = PrivacySnapshot()
    private(set) var apps: [NSRunningApplication] = []
    private(set) var microphoneSince = Date.now
    private(set) var cameraSince = Date.now
    private(set) var isMuted = false
    private(set) var canMute = true
    @ObservationIgnored private var didMute = false
    @ObservationIgnored private let setMuted: (Bool) -> Bool

    init(setMuted: @escaping (Bool) -> Bool = { SystemMicrophone.setMuted($0) }) { self.setMuted = setMuted }

    var pageHeight: CGFloat {
        CardHeight.list(snapshot.microphone && snapshot.camera ? 2 : 1, rowHeight: 54, spacing: 10, padding: 10)
    }

    func update(_ new: PrivacySnapshot) -> Bool {
        guard new != snapshot else { return false }
        let changedActivity = new.isActive != snapshot.isActive
        if new.microphone, !snapshot.microphone {
            microphoneSince = .now
            canMute = true
            isMuted = SystemMicrophone.isMuted
        }
        if new.camera, !snapshot.camera { cameraSince = .now }
        if !new.microphone { giveMicrophoneBack() }
        snapshot = new
        apps = Array(Set(new.listeners)).sorted().compactMap(NSRunningApplication.init(processIdentifier:))
            .filter { $0.activationPolicy == .regular }
        return changedActivity || new.isActive
    }

    func toggleMute() {
        Feedback.play(.tick)
        let muted = !SystemMicrophone.isMuted
        canMute = setMuted(muted)
        guard canMute else { return }
        isMuted = muted
        didMute = muted
    }

    /// The switch is for the whole Mac: it must not stay off once its button is gone.
    func giveMicrophoneBack() {
        guard didMute else { return }
        didMute = false
        isMuted = false
        _ = setMuted(false)
    }

    func end() {
        giveMicrophoneBack()
        snapshot = PrivacySnapshot()
        apps = []
    }
}

private extension IslandActivity {
    static func privacy(_ model: PrivacyModel) -> Self {
        IslandActivity(key: "privacy", priority: .low, accent: model.snapshot.camera ? .green : .orange, compactWidth: 50) {
            PrivacyDots(model: model)
        } trailing: {
            ListenerIcons(apps: model.apps, size: 16)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } expanded: {
            PrivacyPage(model: model)
        }
        .fitted(to: model.pageHeight)
        .bubble { PrivacyDots(model: model, size: 9, spacing: 2) }
    }
}

struct PrivacyDots: View {
    let model: PrivacyModel
    var size: CGFloat = 12
    var spacing: CGFloat = 5

    var body: some View {
        HStack(spacing: spacing) {
            if model.snapshot.microphone {
                Image(systemName: "mic.fill").foregroundStyle(.orange)
            }
            if model.snapshot.camera {
                Image(systemName: "video.fill").foregroundStyle(.green)
            }
        }
        .font(.system(size: size, weight: .semibold))
    }
}

private struct ListenerIcons: View {
    let apps: [NSRunningApplication]
    let size: CGFloat

    var body: some View {
        HStack(spacing: -size * 0.3) {
            ForEach(apps.prefix(3), id: \.processIdentifier) { app in
                if let icon = app.icon {
                    Image(nsImage: icon).resizable().frame(width: size, height: size)
                }
            }
        }
    }
}

private struct PrivacyPage: View {
    let model: PrivacyModel

    var body: some View {
        VStack(spacing: 10) {
            if model.snapshot.microphone {
                ActivityCard(Text("Microphone in use")) {
                    if model.apps.count == 1, let icon = model.apps[0].icon {
                        Image(nsImage: icon).resizable()
                    } else {
                        CardIcon(systemImage: model.isMuted ? "mic.slash.fill" : "mic.fill", tint: model.isMuted ? .red : .orange)
                    }
                } detail: {
                    HStack(spacing: 6) {
                        if !model.apps.isEmpty {
                            Text(verbatim: ListFormatter.localizedString(byJoining: model.apps.compactMap(\.localizedName)))
                        }
                        ElapsedText(since: model.microphoneSince).foregroundStyle(.orange)
                    }
                } actions: {
                    RoundButton(
                        systemImage: model.isMuted ? "mic.slash.fill" : "mic.fill",
                        help: model.canMute ? (model.isMuted ? "Unmute" : "Mute") : "This microphone cannot be muted from here",
                        size: 34, tint: model.isMuted ? .red : nil, action: model.toggleMute
                    )
                    .disabled(!model.canMute)
                    .opacity(model.canMute ? 1 : 0.4)
                    settings("Privacy_Microphone")
                }
            }
            if model.snapshot.camera {
                ActivityCard(Text("Camera in use")) {
                    CardIcon(systemImage: "video.fill", tint: .green)
                } detail: {
                    ElapsedText(since: model.cameraSince).foregroundStyle(.green)
                } actions: {
                    settings("Privacy_Camera")
                }
            }
        }
        .padding(.vertical, model.snapshot.microphone && model.snapshot.camera ? 10 : 0)
    }

    private func settings(_ pane: String) -> some View {
        RoundButton(systemImage: "gearshape.fill", help: "Choose which apps can", size: 34) { Permission.openPrivacySettings(pane) }
    }
}
