import AppKit
import NesosAPI
import NesosKit
import os
import SwiftUI

/// The sessions of one coding agent. Each has its own switch, page and settings.
public final class AgentFeature: IslandFeature {
    public let descriptor: FeatureDescriptor
    private let agent: CodingAgent
    private let model: AgentModel

    static func announcesEnd(_ agent: CodingAgent) -> Setting<Bool> { .feature(FeatureID(agent.rawValue), "announcesEnd", default: true) }
    static func usesShortcuts(_ agent: CodingAgent) -> Setting<Bool> { .feature(FeatureID(agent.rawValue), "shortcuts", default: true) }
    /// Whether the agent has ever called. Codex does not until the user trusts the hooks.
    static func hasCalled(_ agent: CodingAgent) -> Setting<Bool> { .feature(FeatureID(agent.rawValue), "hasCalled", default: false) }

    public static func claudeCode() -> AgentFeature { AgentFeature(.claude) }
    public static func codex() -> AgentFeature { AgentFeature(.codex) }

    init(_ agent: CodingAgent) {
        self.agent = agent
        model = AgentModel(agent)
        descriptor = FeatureDescriptor(
            id: FeatureID(agent.rawValue),
            name: "\(agent.name)",
            systemImage: agent.symbol,
            summary: "Shows your \(agent.name) sessions, and lets you answer them from the island.",
            category: .tools,
            tint: agent.tint
        )
        model.didHear = {
            if !Self.hasCalled(agent).value { Self.hasCalled(agent).value = true }
        }
    }

    public var isAvailable: Bool { FileManager.default.fileExists(atPath: agent.folder.path) }

    public func makeHomeWidget() -> AnyView? {
        AnyView(AgentPage(model: model))
    }

    public var pageHeight: CGFloat? { AgentPage.height(for: model.sessions.count) }

    public var isPageIdle: Bool { model.sessions.isEmpty }

    public var settingsTexts: [LocalizedStringResource] { ["Connection", "Answer with the keyboard"] }

    public func makeSettingsView() -> AnyView? {
        AnyView(AgentSettings(model: model))
    }

    public func run(in context: IslandContext) async {
        model.context = context
        let model = model
        do {
            let server = try SocketServer(path: agent.socketPath, maximumMessage: HookRelay.maximumMessage) { message in
                AgentEvent(message)?.name == "PermissionRequest"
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
            context.logger.error("\(self.agent.name, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            model.status = .failed(String(describing: error))
        }
    }
}

private struct AgentSettings: View {
    let model: AgentModel

    private let hooks: HookConnection
    @AppStorage private var announcesEnd: Bool
    @AppStorage private var usesShortcuts: Bool
    @AppStorage private var hasCalled: Bool
    @State private var connection: HookConnection.Status
    @State private var isConfirming = false
    @State private var failure: String?

    init(model: AgentModel) {
        self.model = model
        hooks = HookConnection(model.agent)
        let (end, shortcuts, called) = (AgentFeature.announcesEnd(model.agent), AgentFeature.usesShortcuts(model.agent), AgentFeature.hasCalled(model.agent))
        _announcesEnd = AppStorage(wrappedValue: end.defaultValue, end.key)
        _usesShortcuts = AppStorage(wrappedValue: shortcuts.defaultValue, shortcuts.key)
        _hasCalled = AppStorage(wrappedValue: called.defaultValue, called.key)
        _connection = State(initialValue: hooks.status)
    }

    var body: some View {
        let agent = model.agent
        LabeledContent {
            HStack {
                if connection != .disconnected {
                    Button("Disconnect") {
                        perform {
                            try hooks.disconnect()
                            if agent == .codex {
                                model.setConnected(false)
                                hasCalled = false
                            }
                        }
                    }
                }
                if connection != .connected {
                    Button(connection == .outdated ? "Update…" : "Connect…") { isConfirming = true }
                }
            }
        } label: {
            Text("Connection")
            if case .failed(let reason) = model.status {
                Text(verbatim: reason).foregroundStyle(.red)
            } else {
                connectionLabel
            }
            if let failure { Text(verbatim: failure).foregroundStyle(.red) }
        }
        .findable("Connection")
        .onAppear { connection = hooks.status }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            connection = hooks.status
        }
        .alert("Connect Nesos to \(agent.name)?", isPresented: $isConfirming) {
            Button("Connect") {
                perform {
                    try hooks.connect()
                    hasCalled = false
                    if agent == .codex { model.setConnected(true) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("""
            Nesos adds a hook for \(agent.hooks.map(\.event).formatted()) to \
            \((hooks.file.path as NSString).abbreviatingWithTildeInPath).

            The rest of the file stays as it is, and a copy is kept beside it. Disconnect removes the hooks.
            """)
        }
        Toggle("Say when \(agent.shortName) finishes", isOn: $announcesEnd)
        Toggle(isOn: $usesShortcuts) {
            Text("Answer with the keyboard")
            Text("\(AnswerShortcuts.allow) allows and \(AnswerShortcuts.deny) denies, only while the question is on screen.")
        }
        .findable("Answer with the keyboard")
        Text("Your prompts and the replies of \(agent.shortName) never reach the island, only the name of the folder and what needs your answer.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    @ViewBuilder private var connectionLabel: some View {
        let agent = model.agent
        switch connection {
        case .connected where agent == .codex && !hasCalled:
            Text("One step left: type /hooks in Codex, and trust those of Nesos. Codex ignores them until then.").foregroundStyle(.orange)
        case .connected: Text("Connected. New sessions show in the island.").foregroundStyle(.green)
        case .disconnected: Text("\(agent.name) doesn't know Nesos yet.")
        case .outdated: Text("Connected to another copy of Nesos, or to an older version.")
        case .unreadable(let reason): Text(verbatim: reason).foregroundStyle(.red)
        }
    }

    private func perform(_ change: () throws -> Void) {
        do {
            try change()
            failure = nil
        } catch {
            failure = (error as? APIError)?.description ?? error.localizedDescription
        }
        connection = hooks.status
    }
}
