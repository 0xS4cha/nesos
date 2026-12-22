import AppKit
import NesosKit
import os
import SwiftUI

public final class UpdatesFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "updates",
        name: "Updates",
        systemImage: "arrow.down.circle",
        summary: "Checks GitHub once a day for a new version of Nesos.",
        category: .other,
        tint: .blue,
        enabledByDefault: true
    )

    static let checksAutomatically = Setting.feature("updates", "automatic", default: true)
    static let skippedVersion = Setting.feature("updates", "skipped", default: "")

    private let model = UpdatesModel()

    public init() {}

    public func makeSettingsView() -> AnyView? {
        AnyView(UpdatesSettings(model: model))
    }

    public func run(in context: IslandContext) async {
        model.context = context
        try? await Task.sleep(for: .seconds(10))
        while !Task.isCancelled {
            if Self.checksAutomatically.value {
                await model.check(manual: false)
            }
            try? await Task.sleep(for: .seconds(24 * 60 * 60))
        }
    }
}

@MainActor
@Observable
final class UpdatesModel {
    enum Status: Equatable {
        case idle, checking, upToDate, available(String), failed
    }

    private(set) var status = Status.idle
    private(set) var lastCheck: Date?
    @ObservationIgnored var context: IslandContext?
    private static let logger = Logger(subsystem: "app.nesos", category: "updates")

    func check(manual: Bool) async {
        guard let current = UpdateChecker.currentVersion else {
            status = .failed
            return
        }
        status = .checking
        do {
            let release = try await UpdateChecker.latest()
            lastCheck = .now
            guard let release, UpdateChecker.isNewer(release.version, than: current) else {
                status = .upToDate
                return
            }
            status = .available(release.version)
            if manual || release.version != UpdatesFeature.skippedVersion.value {
                context?.present(.update(release, model: self))
            }
        } catch {
            Self.logger.notice("Update check failed: \(String(describing: error), privacy: .public)")
            status = .failed
        }
    }

    func download(_ release: Release) {
        NSWorkspace.shared.open(release.download ?? release.page)
        context?.dismiss("update")
    }

    func later() {
        context?.dismiss("update")
    }

    func skip(_ release: Release) {
        UpdatesFeature.skippedVersion.value = release.version
        context?.dismiss("update")
    }
}

private extension IslandActivity {
    static func update(_ release: Release, model: UpdatesModel) -> Self {
        IslandActivity(key: "update", priority: .high, accent: .blue, compactWidth: 92) {
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.blue)
        } trailing: {
            Text(release.version)
                .foregroundStyle(.blue)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } expanded: {
            UpdateCard(release: release, model: model)
        }
    }
}

private struct UpdateCard: View {
    let release: Release
    let model: UpdatesModel

    private var summary: String {
        release.notes
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("- ") }
            .prefix(3)
            .map { String($0.dropFirst(2)).replacingOccurrences(of: "**", with: "") }
            .joined(separator: "\n")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 40))
                .foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 6) {
                Text("Nesos \(release.version) is available")
                    .font(.system(size: 15, weight: .semibold))
                if !summary.isEmpty {
                    Text(summary)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    Button("Download") { model.download(release) }
                        .buttonStyle(.borderedProminent)
                    Button("Release Notes") { NSWorkspace.shared.open(release.page) }
                    Spacer()
                    Button("Later") { model.later() }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    Button("Skip") { model.skip(release) }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Don't remind me about this version")
                }
                .controlSize(.small)
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct UpdatesSettings: View {
    let model: UpdatesModel
    @AppStorage(UpdatesFeature.checksAutomatically.key) private var automatic = UpdatesFeature.checksAutomatically.defaultValue

    var body: some View {
        Toggle("Check every day", isOn: $automatic)
        LabeledContent {
            Button("Check Now") {
                Task { await model.check(manual: true) }
            }
            .disabled(model.status == .checking)
        } label: {
            Text("Version \(UpdateChecker.currentVersion ?? "dev")")
            Text(statusText)
        }
    }

    private var statusText: String {
        switch model.status {
        case .idle: String(localized: "Not checked yet")
        case .checking: String(localized: "Checking…")
        case .upToDate: String(localized: "Up to date")
        case .available(let version): String(localized: "Version \(version) is available")
        case .failed: String(localized: "Could not reach GitHub")
        }
    }
}
