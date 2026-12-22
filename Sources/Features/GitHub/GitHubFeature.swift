import AppKit
import NesosKit
import SwiftUI

public final class GitHubFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "github",
        name: "GitHub Actions",
        systemImage: "checkmark.seal.fill",
        summary: "Follows the builds your pushes start, and opens the step that failed.",
        category: .tools,
        tint: .purple
    )

    private let model = GitHubModel()

    public init() {}

    public var isAvailable: Bool { GitHubClient.tool != nil }

    public func makeHomeWidget() -> AnyView? {
        AnyView(BuildsPage(model: model))
    }

    public var pageHeight: CGFloat? { CardHeight.list(model.builds.count, rowHeight: 30, spacing: 6, padding: 6) }

    /// A failure stays, to say what to do about it.
    public var isPageIdle: Bool {
        if case .failed = model.status { return false }
        return model.builds.isEmpty
    }

    public func makeSettingsView() -> AnyView? {
        AnyView(GitHubSettings(model: model))
    }

    public func run(in context: IslandContext) async {
        model.context = context
        model.begin()
        while !Task.isCancelled {
            if !ScreenLock.isLocked { await model.refresh() }
            try? await Task.sleep(for: model.isLive ? GitHubModel.livePause : GitHubModel.idlePause)
        }
        model.end()
    }
}

private struct GitHubSettings: View {
    let model: GitHubModel

    var body: some View {
        LabeledContent("Status") {
            switch model.status {
            case .off: Text("Off")
            case .connecting: Text("Connecting…")
            case .connected(let login):
                Label("Connected as \(login)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .failed(.notInstalled): Text("The gh command is missing.").foregroundStyle(.red)
            case .failed(.signedOut): Text("Signed out").foregroundStyle(.red)
            case .failed(.unavailable(let reason)): Text(verbatim: reason).foregroundStyle(.red).lineLimit(2)
            }
        }
        if model.status == .failed(.signedOut) {
            LabeledContent("In Terminal") {
                Text(verbatim: "gh auth login").font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
            }
        }
        Text("Uses GitHub's own gh command and its account. Nesos never sees your password or token.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
