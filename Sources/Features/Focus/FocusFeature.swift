import AppKit
import NesosKit
import NesosSystem
import os
import SwiftUI

public final class FocusFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "focus",
        name: "Focus",
        systemImage: "moon.fill",
        summary: "When a Focus turns on or off. Needs Full Disk Access.",
        category: .system,
        tint: .indigo
    )

    public init() {}

    public var permissions: [Permission] {
        [Permission(
            id: "fullDiskAccess",
            title: "Full Disk Access",
            reason: "macOS keeps the current Focus and your notifications in protected files.",
            systemImage: "externaldrive.fill",
            isGranted: { FocusMonitor.isReadable },
            request: { Permission.openPrivacySettings("Privacy_AllFiles") }
        )]
    }

    public func run(in context: IslandContext) async {
        guard FocusMonitor.isReadable else {
            context.logger.notice("Focus needs Full Disk Access")
            await untilCancelled()
            return
        }
        var previous: FocusMode??
        for await mode in FocusMonitor.updates() {
            defer { previous = .some(mode) }
            guard let last = previous, last != mode else { continue }
            if let mode {
                context.present(.focus(name: mode.name, systemImage: mode.systemImage, on: true))
            } else if let last {
                context.present(.focus(name: last.name, systemImage: last.systemImage, on: false))
            }
        }
    }

    public func makeSettingsView() -> AnyView? {
        AnyView(FocusSettings())
    }
}

private extension IslandActivity {
    static func focus(name: String, systemImage: String, on: Bool) -> Self {
        let tint: Color = on ? .indigo : .secondary
        return IslandActivity(
            key: "focus",
            priority: .critical,
            lifetime: .transient(.seconds(3)),
            accent: on ? .indigo : nil,
            compactWidth: 110
        ) {
            HStack(spacing: 6) {
                Image(systemName: systemImage).foregroundStyle(tint)
                Text(name)
            }
        } trailing: {
            Text(on ? "On" : "Off").foregroundStyle(tint)
        }
    }
}

private struct FocusSettings: View {
    @State private var readable = FocusMonitor.isReadable

    var body: some View {
        if !readable {
            LabeledContent("Full Disk Access is needed to read the active Focus") {
                Button("Open Privacy Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                readable = FocusMonitor.isReadable
            }
        }
    }
}
