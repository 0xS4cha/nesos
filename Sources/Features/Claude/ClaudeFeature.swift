import AppKit
import NesosAPI
import NesosKit
import os
import SwiftUI

public final class ClaudeFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "claude",
        name: "Claude Code",
        systemImage: "sparkles",
        summary: "Shows your Claude Code sessions, and lets you answer them from the island.",
        category: .tools,
        tint: ClaudePalette.tint
    )

    static let announcesEnd = Setting.feature("claude", "announcesEnd", default: true)
    static let usesShortcuts = Setting.feature("claude", "shortcuts", default: true)

    private let model = ClaudeModel()

    public init() {}

    public var isAvailable: Bool { ClaudeConnection.isClaudeInstalled }

    public func makeHomeWidget() -> AnyView? {
        AnyView(ClaudePage(model: model))
    }

    public var pageHeight: CGFloat? { ClaudePage.height(for: model.sessions.count) }

    public var isPageIdle: Bool { model.sessions.isEmpty }

    public func makeSettingsView() -> AnyView? {
        AnyView(ClaudeSettings(model: model))
    }

    public func run(in context: IslandContext) async {
        model.context = context
        let model = model
        do {
            let server = try SocketServer(path: ClaudeRelay.socketPath, maximumMessage: ClaudeRelay.maximumMessage) { message in
                ClaudeEvent(message)?.name == "PermissionRequest"
            } handler: { message in
                await model.receive(message)
            }
            defer { server.stop() }
            model.status = .listening
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                model.removeDeadSessions()
            }
            model.stop()
            model.status = .off
        } catch {
            context.logger.error("Claude Code failed: \(String(describing: error), privacy: .public)")
            model.status = .failed(String(describing: error))
        }
    }
}

private struct ClaudeSettings: View {
    let model: ClaudeModel

    @AppStorage(ClaudeFeature.announcesEnd.key) private var announcesEnd = ClaudeFeature.announcesEnd.defaultValue
    @AppStorage(ClaudeFeature.usesShortcuts.key) private var usesShortcuts = ClaudeFeature.usesShortcuts.defaultValue
    @State private var connection = ClaudeConnection.status()
    @State private var isConfirming = false
    @State private var failure: String?

    var body: some View {
        LabeledContent {
            HStack {
                if connection != .disconnected {
                    Button("Disconnect") { perform { try ClaudeConnection.disconnect() } }
                }
                if connection != .connected {
                    Button(connection == .outdated ? "Update…" : "Connect…") { isConfirming = true }
                }
            }
        } label: {
            Text("Connection")
            switch connection {
            case .connected: Text("Connected. New sessions show in the island.").foregroundStyle(.green)
            case .disconnected: Text("Claude Code doesn't know Nesos yet.")
            case .outdated: Text("Connected to another copy of Nesos, or to an older version.")
            case .unreadable(let reason): Text(verbatim: reason).foregroundStyle(.red)
            }
            if let failure { Text(verbatim: failure).foregroundStyle(.red) }
            if case .failed(let reason) = model.status { Text(verbatim: reason).foregroundStyle(.red) }
        }
        .alert("Connect Nesos to Claude Code?", isPresented: $isConfirming) {
            Button("Connect") { perform { try ClaudeConnection.connect() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("""
            Nesos adds a hook for \(ClaudeConnection.events.map(\.name).formatted()) to \
            \((ClaudeConnection.settings.path as NSString).abbreviatingWithTildeInPath).

            The rest of the file stays as it is, and a copy is kept beside it. Disconnect removes the hooks.
            """)
        }
        Toggle("Say when Claude finishes", isOn: $announcesEnd)
        Toggle(isOn: $usesShortcuts) {
            Text("Answer with the keyboard")
            Text("\(AnswerShortcuts.allow) allows and \(AnswerShortcuts.deny) denies, only while the question is on screen.")
        }
        Text("Your prompts and Claude's replies never reach the island, only the name of the folder and what needs your answer.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func perform(_ change: () throws -> Void) {
        do {
            try change()
            failure = nil
        } catch {
            failure = (error as? APIError)?.description ?? error.localizedDescription
        }
        connection = ClaudeConnection.status()
    }
}
