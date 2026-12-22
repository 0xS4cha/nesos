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
            listeners: microphone ? CaptureDevices.audioProcesses().filter(\.isRunningInput).map(\.responsiblePID) : []
        )
    }
}

@MainActor
@Observable
final class PrivacyModel {
    private(set) var snapshot = PrivacySnapshot()
    private(set) var apps: [NSRunningApplication] = []

    func update(_ new: PrivacySnapshot) -> Bool {
        guard new != snapshot else { return false }
        let changedActivity = new.isActive != snapshot.isActive
        snapshot = new
        apps = Array(Set(new.listeners)).sorted().compactMap(NSRunningApplication.init(processIdentifier:))
            .filter { $0.activationPolicy == .regular }
        return changedActivity || new.isActive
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
    }
}

private struct PrivacyDots: View {
    let model: PrivacyModel

    var body: some View {
        HStack(spacing: 5) {
            if model.snapshot.microphone {
                Image(systemName: "mic.fill").foregroundStyle(.orange)
            }
            if model.snapshot.camera {
                Image(systemName: "video.fill").foregroundStyle(.green)
            }
        }
        .font(.system(size: 12, weight: .semibold))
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
        VStack(alignment: .leading, spacing: 14) {
            if model.snapshot.microphone {
                row(symbol: "mic.fill", tint: .orange, title: "Microphone in use",
                    detail: model.apps.isEmpty ? nil : ListFormatter.localizedString(byJoining: model.apps.compactMap(\.localizedName)))
            }
            if model.snapshot.camera {
                row(symbol: "video.fill", tint: .green, title: "Camera in use", detail: nil)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func row(symbol: String, tint: Color, title: LocalizedStringKey, detail: String?) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.18), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold))
                if let detail {
                    Text(detail).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            if detail != nil {
                ListenerIcons(apps: model.apps, size: 24)
            }
        }
    }
}
