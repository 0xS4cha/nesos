import AppKit
import NesosKit
import NesosSystem
import os
import SwiftUI

public final class MediaKeysFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "mediakeys",
        name: "Replace macOS Indicators",
        systemImage: "keyboard",
        summary: "Hide the macOS volume and brightness indicator: the island shows them. Needs Accessibility.",
        category: .system,
        tint: .gray,
        enabledByDefault: true
    )

    static let step = 1.0 / 16
    static let fineStep = 1.0 / 64

    private let tap = MediaKeyTap()

    public init() {}

    public var permissions: [Permission] {
        [Permission(
            id: "accessibility",
            title: "Accessibility",
            reason: "To catch the volume and brightness keys, mute calls from the call app itself, and stop a screen recording.",
            systemImage: "accessibility",
            isGranted: { MediaKeyTap.isTrusted },
            request: { Permission.requestAccessibility() }
        )]
    }

    public func run(in context: IslandContext) async {
        while !Task.isCancelled {
            if MediaKeyTap.isTrusted, tap.start(Self.handle) {
                await untilCancelled()
                break
            }
            try? await Task.sleep(for: .seconds(3))
        }
        tap.stop()
    }

    public func makeSettingsView() -> AnyView? {
        AnyView(MediaKeysSettings())
    }

    private static func handle(_ key: MediaKey, fine: Bool) -> Bool {
        let step = fine ? fineStep : step
        switch key {
        case .soundUp, .soundDown:
            guard let level = SystemVolume.level() else { return false }
            let base = level.isMuted ? 0 : level.value
            SystemVolume.set(snap(base + (key == .soundUp ? step : -step), to: step))
        case .mute:
            guard let level = SystemVolume.level() else { return false }
            SystemVolume.setMuted(!level.isMuted)
        case .brightnessUp, .brightnessDown:
            guard let display = DisplayBrightness.builtInDisplay(),
                  let current = DisplayBrightness.brightness(of: display) else { return false }
            DisplayBrightness.set(snap(current + (key == .brightnessUp ? step : -step), to: step))
        }
        return true
    }

    private static func snap(_ value: Double, to step: Double) -> Double {
        min(max((value / step).rounded() * step, 0), 1)
    }
}

private struct MediaKeysSettings: View {
    @State private var trusted = MediaKeyTap.isTrusted

    var body: some View {
        if trusted {
            Label("Active: the volume and brightness keys go through Nesos", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else {
            LabeledContent("Accessibility access is needed to catch the keys") {
                Button("Grant Access") { Permission.requestAccessibility() }
            }
            .task {
                while !Task.isCancelled, !trusted {
                    try? await Task.sleep(for: .seconds(2))
                    trusted = MediaKeyTap.isTrusted
                }
            }
        }
    }
}
