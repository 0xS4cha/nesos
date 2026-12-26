import AppKit
import NesosKit
import SwiftUI

public final class UpdatesFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "updates",
        name: "Updates",
        systemImage: "arrow.down.circle",
        summary: "Finds new versions of Nesos once a day, and installs them in one click.",
        category: .other,
        tint: .blue,
        enabledByDefault: true
    )

    static let checksAutomatically = Setting.feature("updates", "automatic", default: true)

    private let model = UpdatesModel()
    private let news = NewsModel()

    public init() {}

    public var settingsTexts: [LocalizedStringResource] { ["Check every day", "Check Now", "What’s new in Nesos"] }

    public func makeSettingsView() -> AnyView? {
        AnyView(UpdatesSettings(model: model, news: news))
    }

    public func run(in context: IslandContext) async {
        model.context = context
        news.context = context
        model.start()
        // The island comes first. A new user has the welcome window instead.
        let isNewUser = IslandSettings.onboardingRevision.value == 0
        try? await Task.sleep(for: .seconds(2))
        if !Task.isCancelled { news.start(version: UpdatesModel.currentVersion, isNewUser: isNewUser) }
        try? await Task.sleep(for: .seconds(8))
        while !Task.isCancelled {
            if Self.checksAutomatically.value { model.check(manual: false) }
            try? await Task.sleep(for: .seconds(24 * 60 * 60))
        }
        model.later()
        news.context = nil
    }
}

extension IslandActivity {
    static func update(_ model: UpdatesModel) -> Self {
        IslandActivity(key: "update", priority: .high, accent: .blue, compactWidth: 92) {
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.blue)
        } trailing: {
            UpdateProgress(model: model)
        } expanded: {
            UpdateCard(model: model)
        }
        .fitted(to: model.pageHeight)
        .hiddenOnLockScreen()
    }
}

private struct UpdateProgress: View {
    let model: UpdatesModel

    var body: some View {
        switch model.status {
        case .available(let release): Text(verbatim: release.version)
        case .downloading(_, let progress?), .preparing(_, let progress):
            LevelRing(value: progress, tint: .blue, lineWidth: 2.5).frame(width: 16, height: 16)
        case .failed, .replaced: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        case .checking, .downloading, .installing: ProgressView().controlSize(.mini)
        case .idle, .upToDate: EmptyView()
        }
    }
}

private struct UpdateCard: View {
    let model: UpdatesModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 3) {
                    title.font(.system(size: 17, weight: .semibold)).lineLimit(1)
                    detail
                        .font(.system(size: 12))
                        .foregroundStyle(.ink(.soft))
                        .lineLimit(3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if model.isWaiting { ProgressView().controlSize(.small).frame(width: 34) }
            }
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var title: some View {
        switch model.status {
        case .available(let release): Text("Nesos \(release.version) is available")
        case .downloading: Text("Downloading…")
        case .preparing: Text("Checking the download…")
        case .installing: Text("Installing, Nesos will reopen…")
        case .failed: Text("The update did not install")
        case .replaced: Text("Open Nesos again first")
        case .idle, .checking, .upToDate: Text("Checking…")
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch model.status {
        case .available(let release): Text(verbatim: release.highlights.joined(separator: "\n"))
        case .downloading(let release?, _), .preparing(let release?, _), .installing(let release?):
            Text(verbatim: "Nesos \(release.version)")
        case .failed(let reason): Text(verbatim: reason)
        case .replaced: Text("Nesos was replaced on your disk while it was open.")
        default: EmptyView()
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch model.status {
        case .available:
            HStack(spacing: 8) {
                AnswerButton("Skip", isReady: true) { model.skip() }
                    .help("Don't remind me about this version")
                AnswerButton("Later", isReady: true) { model.later() }
                AnswerButton("Release Notes", isReady: true) { model.openPage() }
                AnswerButton("Update", isProminent: true, isReady: true) { model.install() }
            }
        case .failed:
            HStack(spacing: 8) {
                AnswerButton("Close", isReady: true) { model.close() }
                AnswerButton("Download from GitHub", isProminent: true, isReady: true) {
                    model.openPage()
                    model.close()
                }
            }
        case .replaced:
            HStack(spacing: 8) {
                AnswerButton("Later", isReady: true) { model.later() }
                AnswerButton("Reopen", isProminent: true, isReady: true) { model.reopen() }
            }
        case .downloading(_, let progress):
            HStack(spacing: 12) {
                LevelGauge(value: progress ?? 0, tint: .blue)
                RoundButton(systemImage: "xmark", help: "Cancel", size: 24) { model.cancel() }
            }
        case .preparing(_, let progress):
            LevelGauge(value: progress, tint: .blue)
        case .installing, .checking, .idle, .upToDate:
            EmptyView()
        }
    }
}

private extension UpdatesModel {
    /// Busy, with no progress to give.
    var isWaiting: Bool {
        switch status {
        case .installing, .checking, .idle, .upToDate: true
        case .available, .downloading, .preparing, .failed, .replaced: false
        }
    }

    var pageHeight: CGFloat {
        switch status {
        case .installing, .checking, .idle, .upToDate: CardHeight.row
        case .downloading, .preparing: CardHeight.rowWithGauge
        case .available(let release): release.highlights.count > 2 ? 146 : 130
        case .failed, .replaced: 136
        }
    }
}

private struct UpdatesSettings: View {
    let model: UpdatesModel
    let news: NewsModel
    @AppStorage(UpdatesFeature.checksAutomatically.key) private var automatic = UpdatesFeature.checksAutomatically.defaultValue

    var body: some View {
        Toggle("Check every day", isOn: $automatic).findable("Check every day")
        LabeledContent {
            if case .available = model.status {
                Button("Update") { model.install() }
            } else if model.status == .replaced {
                Button("Reopen") { model.reopen() }
            } else {
                Button("Check Now") { model.check(manual: true) }
                    .disabled(model.isBusy)
            }
        } label: {
            Text("Version \(UpdatesModel.currentVersion ?? "dev")")
            Text(statusText)
        }
        .findable("Check Now")
        let latest = Novelty.latest(in: UpdatesModel.currentVersion ?? "")
        LabeledContent("What’s new in Nesos") {
            Button("Show") { news.show(latest) }.disabled(latest.isEmpty || news.context == nil)
        }
        .findable("What’s new in Nesos")
        Text("Each update is signed, and Nesos refuses one that was changed on the way.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var statusText: String {
        switch model.status {
        case .idle: String(localized: "Not checked yet")
        case .checking: String(localized: "Checking…")
        case .upToDate: String(localized: "Up to date")
        case .available(let release): String(localized: "Version \(release.version) is available")
        case .downloading: String(localized: "Downloading…")
        case .preparing: String(localized: "Checking the download…")
        case .installing: String(localized: "Installing, Nesos will reopen…")
        case .failed(let reason): reason
        case .replaced: String(localized: "Nesos was replaced on your disk while it was open.")
        }
    }
}
