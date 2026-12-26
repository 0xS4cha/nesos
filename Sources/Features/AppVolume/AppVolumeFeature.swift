import AppKit
import CoreAudio
import NesosKit
import NesosSystem
import os
import SwiftUI

public final class AppVolumeFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "appVolume",
        name: "App Volume",
        systemImage: "slider.horizontal.3",
        summary: "A volume slider for each app playing sound.",
        category: .media,
        tint: .purple
    )

    private let model = AppVolumeModel()

    public init() {}

    public func makeHomeWidget() -> AnyView? {
        AnyView(AppVolumePage(model: model))
    }

    public var pageHeight: CGFloat? { model.pageHeight }

    public var settingsTexts: [LocalizedStringResource] { ["Reset All"] }

    public func makeSettingsView() -> AnyView? {
        AnyView(AppVolumeSettings(model: model))
    }

    public func run(in context: IslandContext) async {
        model.logger = context.logger
        while !Task.isCancelled {
            model.refresh()
            try? await Task.sleep(for: .seconds(2))
        }
        model.releaseAll()
    }
}

struct AudioApp: Identifiable, Equatable {
    let bundleID: String
    let name: String
    let icon: NSImage?
    let processes: [AudioObjectID]
    let isPlaying: Bool

    var id: String { bundleID }
}

@MainActor
@Observable
final class AppVolumeModel {
    static let volumes = Setting.feature("appVolume", "volumes", default: [String: Double]())

    private(set) var apps: [AudioApp] = []
    private(set) var volumes: [String: Double] = AppVolumeModel.volumes.value
    private(set) var failure: String?
    /// Of the Mac. Nil when the output has no volume, such as most screens.
    private(set) var master: VolumeLevel?
    @ObservationIgnored var logger: Logger?
    @ObservationIgnored private var taps: [String: AnyObject] = [:]
    @ObservationIgnored private var outputUID: String?

    var isSupported: Bool {
        if #available(macOS 14.2, *) { true } else { false }
    }

    var pageHeight: CGFloat {
        CardHeight.list(max(apps.count, 1) + 1 + (failure == nil ? 0 : 1), rowHeight: 24, spacing: 8, padding: 8)
    }

    func setMaster(_ value: Double) {
        SystemVolume.set(value)
        readMaster()
    }

    func toggleMasterMute() {
        SystemVolume.setMuted(!(master?.isMuted ?? false))
        readMaster()
    }

    private func readMaster() {
        let level = SystemVolume.level()
        if level != master { master = level }
    }

    func volume(for app: AudioApp) -> Double {
        volumes[app.bundleID] ?? 1
    }

    func setVolume(_ volume: Double, for app: AudioApp) {
        let volume = min(max(volume, 0), 1)
        volumes[app.bundleID] = volume == 1 ? nil : volume
        Self.volumes.value = volumes
        apply(to: app)
    }

    func toggleMute(_ app: AudioApp) {
        setVolume(volume(for: app) == 0 ? 1 : 0, for: app)
    }

    func resetAll() {
        volumes = [:]
        Self.volumes.value = [:]
        releaseAll()
    }

    func releaseAll() {
        guard #available(macOS 14.2, *) else { return }
        taps.values.compactMap { $0 as? AppVolumeTap }.forEach { $0.invalidate() }
        taps = [:]
    }

    func refresh() {
        readMaster()
        guard #available(macOS 14.2, *) else { return }
        let output = CaptureDevices.defaultOutputDevice().flatMap(CaptureDevices.uid(of:))
        if output != outputUID {
            outputUID = output
            releaseAll()
        }
        let processes = CaptureDevices.audioProcesses()
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        var grouped: [String: (app: NSRunningApplication, objects: [AudioObjectID], playing: Bool)] = [:]
        for process in processes {
            guard let owner = Self.owner(of: process, among: running), let bundleID = owner.bundleIdentifier else { continue }
            var entry = grouped[bundleID] ?? (owner, [], false)
            entry.objects.append(process.objectID)
            entry.playing = entry.playing || process.isRunningOutput
            grouped[bundleID] = entry
        }
        apps = grouped
            .filter { $0.value.playing || volumes[$0.key] != nil }
            .map { AudioApp(bundleID: $0.key, name: $0.value.app.localizedName ?? $0.key, icon: $0.value.app.icon,
                            processes: $0.value.objects.sorted(), isPlaying: $0.value.playing) }
            .sorted { ($0.isPlaying ? 0 : 1, $0.name) < ($1.isPlaying ? 0 : 1, $1.name) }
        let live = Set(apps.map(\.bundleID))
        for bundleID in taps.keys where !live.contains(bundleID) {
            (taps.removeValue(forKey: bundleID) as? AppVolumeTap)?.invalidate()
        }
        apps.forEach(apply)
    }

    private func apply(to app: AudioApp) {
        guard #available(macOS 14.2, *) else { return }
        let volume = Float(volume(for: app))
        let existing = taps[app.bundleID] as? AppVolumeTap
        if volume == 1 {
            existing?.invalidate()
            taps[app.bundleID] = nil
            if volumes.isEmpty, failure != nil { failure = nil }
            return
        }
        if let existing, existing.processes == app.processes, existing.outputUID == outputUID {
            existing.gain.value = volume
            return
        }
        existing?.invalidate()
        guard let outputUID else { return }
        do {
            taps[app.bundleID] = try AppVolumeTap(processes: app.processes, outputUID: outputUID, volume: volume)
            failure = nil
        } catch {
            taps[app.bundleID] = nil
            failure = String(localized: "macOS refused to adjust this app. Allow Nesos in Privacy & Security › Screen & System Audio Recording.")
            logger?.error("App volume tap failed for \(app.bundleID, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    private static func owner(of process: AudioProcess, among apps: [NSRunningApplication]) -> NSRunningApplication? {
        if let app = apps.first(where: { $0.processIdentifier == process.pid || $0.processIdentifier == process.responsiblePID }) {
            return app
        }
        guard let bundleID = process.bundleID else { return nil }
        return apps
            .filter { app in app.bundleIdentifier.map { bundleID.hasPrefix($0 + ".") } ?? false }
            .max { ($0.bundleIdentifier?.count ?? 0) < ($1.bundleIdentifier?.count ?? 0) }
    }
}

private struct AppVolumePage: View {
    let model: AppVolumeModel

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                VolumeRow(
                    name: Text("Mac volume"), volume: model.master.map { $0.isMuted ? 0 : $0.value },
                    change: model.setMaster, mute: model.toggleMasterMute
                ) {
                    Image(systemName: "laptopcomputer").font(.system(size: 15)).foregroundStyle(.ink(.soft))
                }
                ForEach(model.apps) { app in
                    VolumeRow(name: Text(verbatim: app.name), volume: model.volume(for: app)) {
                        model.setVolume($0, for: app)
                    } mute: {
                        model.toggleMute(app)
                    } icon: {
                        if let icon = app.icon {
                            Image(nsImage: icon).resizable().opacity(app.isPlaying ? 1 : 0.5)
                        } else {
                            Image(systemName: "app.fill").resizable()
                        }
                    }
                }
                if !model.isSupported {
                    note("One volume per app needs macOS 14.2 or later")
                } else if model.apps.isEmpty {
                    note("Apps that play sound appear here")
                }
                if let failure = model.failure {
                    Text(verbatim: failure)
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 8)
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.ink(.quiet))
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
            .padding(.leading, 34)
    }
}

private struct VolumeRow<Icon: View>: View {
    let name: Text
    let volume: Double?
    let change: (Double) -> Void
    let mute: () -> Void
    @ViewBuilder let icon: Icon

    var body: some View {
        HStack(spacing: 10) {
            icon.frame(width: 24, height: 24)
            name
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
                .frame(width: 96, alignment: .leading)
            LevelSlider(value: volume ?? 1, change: change)
            Text(verbatim: volume?.formatted(.percent.precision(.fractionLength(0))) ?? "–")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .trailing)
            Button(action: mute) {
                Image(systemName: volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .foregroundStyle(volume == 0 ? .red : .white)
                    .frame(width: 22, height: 22)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(volume == 0 ? "Unmute" : "Mute")
        }
        .disabled(volume == nil)
        .opacity(volume == nil ? 0.4 : 1)
    }
}

private struct AppVolumeSettings: View {
    let model: AppVolumeModel

    var body: some View {
        LabeledContent {
            Button("Reset All", action: model.resetAll)
                .disabled(model.volumes.isEmpty)
        } label: {
            Text("Apps set to 100% play untouched.")
            Text("The first change asks for permission to record system audio: Nesos only scales the sound and sends it straight back to your speakers.")
        }
        .findable("Reset All")
    }
}
