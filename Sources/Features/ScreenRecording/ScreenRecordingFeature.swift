import ApplicationServices
import NesosKit
import NesosSystem
import os
import SwiftUI

public final class ScreenRecordingFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "screenrecording",
        name: "Screen Recording",
        systemImage: "record.circle",
        summary: "A red indicator while your screen is recorded or shared, and a button that stops the recording.",
        category: .system,
        tint: .red
    )

    private let model = RecordingModel()

    public init() {}

    public var permissions: [Permission] {
        [Permission(
            id: "accessibility",
            title: "Accessibility",
            reason: "To catch the volume and brightness keys, mute calls from the call app itself, and stop a screen recording.",
            systemImage: "accessibility",
            isGranted: { AXIsProcessTrusted() },
            request: { Permission.requestAccessibility() }
        )]
    }

    public func run(in context: IslandContext) async {
        guard ScreenWatch.isWatched != nil else {
            context.logger.error("Screen capture state is not available on this macOS")
            return
        }
        var watchedChecks = 0
        while !Task.isCancelled {
            watchedChecks = ScreenWatch.isWatched == true ? watchedChecks + 1 : 0
            if watchedChecks > 0 { model.canStop = ScreenRecorder.isRunning }
            if watchedChecks == 2 {
                context.present(.recording(model, since: .now.addingTimeInterval(-1)))
            } else if watchedChecks == 0 {
                context.dismiss("recording")
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}

@MainActor
@Observable
final class RecordingModel {
    /// Only the recorder of macOS can be stopped from here, not a call that shares the screen.
    var canStop = false

    func stop() {
        Feedback.play(.tick)
        guard AXIsProcessTrusted() else { return Permission.requestAccessibility() }
        ScreenRecorder.stop()
    }
}

extension IslandActivity {
    static func recording(_ model: RecordingModel, since start: Date) -> Self {
        IslandActivity(key: "recording", priority: .high, accent: .red, compactWidth: 56) {
            Image(systemName: "record.circle")
                .foregroundStyle(.red)
                .symbolEffect(.pulse, options: .repeating)
        } trailing: {
            ElapsedText(since: start)
        } expanded: {
            ActivityCard(Text("Screen Recording")) {
                CardIcon(systemImage: "record.circle", tint: .red)
                    .symbolEffect(.pulse, options: .repeating)
            } detail: {
                Text("Your screen is being recorded or shared")
            } actions: {
                CardFigure(Text(start, style: .timer), tint: .red)
                if model.canStop {
                    RoundButton(systemImage: "stop.fill", help: "Stop Recording", size: 40, tint: .red, action: model.stop)
                }
            }
        }
        .fitted(to: CardHeight.row)
    }
}
