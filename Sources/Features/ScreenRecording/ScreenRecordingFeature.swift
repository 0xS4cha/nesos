import NesosKit
import NesosSystem
import os
import SwiftUI

public final class ScreenRecordingFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "screenrecording",
        name: "Screen Recording",
        systemImage: "record.circle",
        summary: "A red indicator while your screen is recorded or shared.",
        category: .system,
        tint: .red
    )

    public init() {}

    public func run(in context: IslandContext) async {
        guard ScreenWatch.isWatched != nil else {
            context.logger.error("Screen capture state is not available on this macOS")
            return
        }
        var watchedChecks = 0
        while !Task.isCancelled {
            watchedChecks = ScreenWatch.isWatched == true ? watchedChecks + 1 : 0
            if watchedChecks == 2 {
                context.present(.recording(since: .now.addingTimeInterval(-1)))
            } else if watchedChecks == 0 {
                context.dismiss("recording")
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}

private extension IslandActivity {
    static func recording(since start: Date) -> Self {
        IslandActivity(key: "recording", priority: .high, accent: .red, compactWidth: 56) {
            Image(systemName: "record.circle")
                .foregroundStyle(.red)
                .symbolEffect(.pulse, options: .repeating)
        } trailing: {
            Text(start, style: .timer)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } expanded: {
            HStack(spacing: 16) {
                Image(systemName: "record.circle")
                    .font(.system(size: 40))
                    .foregroundStyle(.red)
                    .symbolEffect(.pulse, options: .repeating)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Screen Recording").font(.system(size: 16, weight: .semibold))
                    Text("Your screen is being recorded or shared").foregroundStyle(.secondary)
                }
                Spacer()
                Text(start, style: .timer)
                    .font(.system(size: 30, weight: .light))
                    .monospacedDigit()
                    .foregroundStyle(.red)
            }
            .frame(maxHeight: .infinity)
        }
    }
}
