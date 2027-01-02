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

    /// The keys have gone through Nesos on this Mac.
    static let hadAccess = Setting.feature("mediakeys", "hadAccess", default: false)
    /// The card has been answered, or the welcome window asked instead.
    static let hasAsked = Setting.feature("mediakeys", "hasAsked", default: false)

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
        let isNewUser = IslandSettings.onboardingRevision.value == 0
        if isNewUser { Self.hasAsked.value = true }
        if Self.shouldAsk(isTrusted: MediaKeyTap.isTrusted, hadAccess: Self.hadAccess.value, hasAsked: Self.hasAsked.value) {
            context.present(.accessNeeded { isAllowed in
                Self.hadAccess.value = false
                Self.hasAsked.value = true
                context.dismiss("access")
                if isAllowed { Permission.requestAccessibility() }
            })
        }
        while !Task.isCancelled {
            if MediaKeyTap.isTrusted, tap.start(Self.handle) {
                Self.hadAccess.value = true
                context.dismiss("access")
                await untilCancelled()
                break
            }
            try? await Task.sleep(for: .seconds(3))
        }
        tap.stop()
    }

    /// macOS forgets the access when the signature of the app changes, without a word. Someone who never gave it is asked once.
    static func shouldAsk(isTrusted: Bool, hadAccess: Bool, hasAsked: Bool) -> Bool {
        !isTrusted && (hadAccess || !hasAsked)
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

extension IslandActivity {
    static func accessNeeded(answer: @escaping (_ isAllowed: Bool) -> Void) -> Self {
        IslandActivity(key: "access", priority: .high, accent: .orange) {
            Image(systemName: "accessibility").foregroundStyle(.orange)
        } trailing: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        } expanded: {
            AccessCard(answer: answer)
        }
        .peek { Text("Nesos needs Accessibility") }
        .announcing()
        .fitted(to: 136)
        .hiddenOnLockScreen()
    }
}

private struct AccessCard: View {
    let answer: (Bool) -> Void

    var body: some View {
        ActivityCard(Text("Nesos needs Accessibility")) {
            CardIcon(systemImage: "accessibility", tint: .orange)
        } detail: {
            Text("Without it, the macOS volume and brightness indicators show as well.")
        } actions: {
            EmptyView()
        } footer: {
            HStack(spacing: 8) {
                AnswerButton("Skip", isReady: true) { answer(false) }
                AnswerButton("Allow", isProminent: true, isReady: true) { answer(true) }
            }
        }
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
