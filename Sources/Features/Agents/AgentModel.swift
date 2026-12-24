import AppKit
import NesosAPI
import NesosKit
import SwiftUI

struct AgentSession: Identifiable, Equatable {
    enum State: Int {
        case waiting, working, failed, done, idle
        var isLive: Bool { self == .waiting || self == .working }
    }

    let id: String
    var folder: String
    var state: State
    var turn: String?
    var since = Date.now
    var pid: Int32?
    var tty: String?
    var ancestors: [Int32] = []
}

struct AgentQuestion: Identifiable {
    enum Kind: Equatable {
        case permission(tool: String, details: [ToolDetail], rules: [PermissionRule])
        case choices([AgentChoice], input: JSON)
        case plan(String)
    }

    let id: Int
    let session: String
    let kind: Kind
}

@MainActor
@Observable
final class AgentModel {
    enum Status: Equatable { case off, listening, failed(String) }

    private struct Pending {
        let session: String
        let answer: CheckedContinuation<AgentAnswer?, Never>
    }

    static let maximumSessions = 20
    static let maximumQuestions = 16

    let agent: CodingAgent
    var status = Status.off
    /// Called for each event: the agent knows Nesos.
    @ObservationIgnored var didHear: () -> Void = {}
    private(set) var sessions: [AgentSession] = []
    private(set) var questions: [AgentQuestion] = []
    private(set) var isAnswerable = false

    @ObservationIgnored private var disconnected = false
    @ObservationIgnored var context: IslandContext?
    @ObservationIgnored var isLocked: () -> Bool = { ScreenLock.isLocked }
    private var isOutOfReach: Bool { isLocked() || context?.isConcealed == true }
    @ObservationIgnored private var pending: [Int: Pending] = [:]
    @ObservationIgnored private var questionCount = 0
    @ObservationIgnored private var presented: Int?
    @ObservationIgnored private var readiness: Task<Void, Never>?

    init(_ agent: CodingAgent) { self.agent = agent }

    /// One question at a time, oldest first, so a new one never takes the place of the one being read.
    var question: AgentQuestion? { questions.first }

    var ordered: [AgentSession] {
        sessions.sorted { ($0.state.rawValue, $1.since) < ($1.state.rawValue, $0.since) }
    }

    func session(_ id: String) -> AgentSession? { sessions.first { $0.id == id } }

    func label(for session: AgentSession) -> String {
        guard agent == .codex, let id = UUID(uuidString: session.id),
              sessions.contains(where: { $0.id != session.id && $0.folder == session.folder }) else { return session.folder }
        return "\(session.folder) · \(id.uuidString.suffix(6).lowercased())"
    }

    func receive(_ data: Data) async -> Data {
        guard context != nil, !disconnected, let event = AgentEvent(data), !event.isScripted else { return Data() }
        didHear()
        // PostToolUse runs asynchronously. A late hook must never answer or end a newer turn.
        if agent == .codex, let previous = session(event.session) {
            switch event.name {
            case "UserPromptSubmit":
                if let turn = event.turn, turn == previous.turn, previous.state.isLive { return Data() }
                drop(event.session)
            case "PostToolUse", "PermissionRequest", "Stop", "StopFailure", "Interrupt":
                if let turn = event.turn, let active = previous.turn,
                   turn != active || !previous.state.isLive { return Data() }
            default: break
            }
        }
        guard event.name == "PermissionRequest" else {
            handle(event)
            return Data()
        }
        // Nobody can answer here on a locked Mac or under a full-screen video, and some agents only ask in the terminal afterwards.
        guard let kind = kind(of: event), pending.count < Self.maximumQuestions, !(agent.asksAfterHook && isOutOfReach) else {
            update(event, to: .waiting)
            alert(event.session)
            return Data()
        }
        return await ask(kind, event)?.output ?? Data()
    }

    private func kind(of event: AgentEvent) -> AgentQuestion.Kind? {
        if agent == .codex {
            guard let tool = event.tool, !tool.isEmpty, let members = event.input.members, !members.isEmpty else { return nil }
            if tool == "Bash" || tool == "apply_patch" {
                guard let command = event.input["command"]?.string, !command.isEmpty else { return nil }
            }
        }
        switch event.tool {
        case nil: return nil
        case "AskUserQuestion" where agent == .claude: return AgentChoice.list(in: event.input).map { .choices($0, input: event.input) }
        case "ExitPlanMode" where agent == .claude: return .plan(event.input["plan"]?.string ?? "")
        case let tool?:
            let rules = agent == .claude ? event.suggestions.compactMap(PermissionRule.init) : []
            return ToolDetail.lines(for: tool, input: event.input).map {
                .permission(tool: Invisibles.reveal(tool), details: $0, rules: rules)
            }
        }
    }

    private func ask(_ kind: AgentQuestion.Kind, _ event: AgentEvent) async -> AgentAnswer? {
        questionCount += 1
        let id = questionCount
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                pending[id] = Pending(session: event.session, answer: continuation)
                questions.append(AgentQuestion(id: id, session: event.session, kind: kind))
                update(event, to: .waiting)
            }
        } onCancel: {
            Task { @MainActor in self.answer(id, with: nil) }
        }
    }

    /// Without an answer, the question is for the terminal.
    func answer(_ id: Int, with answer: AgentAnswer?) {
        guard let question = pending.removeValue(forKey: id) else { return }
        questions.removeAll { $0.id == id }
        if !isWaiting(question.session) { set(question.session, to: answer == nil && agent.asksAfterHook ? .waiting : .working) }
        question.answer.resume(returning: answer)
        refresh()
    }

    /// Hides the question and leaves it to the terminal. Claude Code ends the hook once it is answered there, Codex only asks there once the hook ends.
    func leave(_ id: Int) {
        if agent.asksAfterHook { return answer(id, with: nil) }
        questions.removeAll { $0.id == id }
        refresh()
    }

    private func isWaiting(_ session: String) -> Bool { pending.values.contains { $0.session == session } }

    private func handle(_ event: AgentEvent) {
        switch event.name {
        case "SessionStart":
            // The agent also starts again in the middle of its work, to make room in its memory.
            if event.source != "compact" || session(event.session) == nil {
                if agent == .codex { drop(event.session) }
                update(event, to: .idle)
            }
        case "UserPromptSubmit": update(event, to: .working, restarts: true)
        case "PostToolUse":
            guard session(event.session)?.state == .waiting, !isWaiting(event.session) else { return }
            update(event, to: .working)
        case "Stop", "StopFailure":
            drop(event.session)
            let wasLive = session(event.session)?.state.isLive ?? false
            update(event, to: event.name == "Stop" ? .done : .failed)
            if wasLive, AgentFeature.announcesEnd(agent).value { alert(event.session) }
        case "Interrupt":
            drop(event.session)
            update(event, to: .idle)
        case "SessionEnd":
            drop(event.session)
            sessions.removeAll { $0.id == event.session }
            if agent == .codex { context?.dismiss("notice-\(event.session)") }
            refresh()
        case "Notification":
            switch event.notification {
            case "permission_prompt", "elicitation_dialog":
                guard !isWaiting(event.session) else { return }
                update(event, to: .waiting)
                alert(event.session)
            case "idle_prompt":
                guard session(event.session)?.state.isLive ?? true else { return }
                drop(event.session)
                update(event, to: .idle)
            default: break
            }
        default: break
        }
    }

    /// Release a batch without briefly presenting each cancelled question.
    private func drop(_ session: String? = nil) {
        for (id, question) in pending where session == nil || question.session == session {
            pending.removeValue(forKey: id)
            question.answer.resume(returning: nil)
        }
        questions.removeAll { pending[$0.id] == nil }
    }

    private func set(_ id: String, to state: AgentSession.State) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[index].state = state
    }

    private func update(_ event: AgentEvent, to state: AgentSession.State, restarts: Bool = false) {
        let folder = event.folder.isEmpty ? agent.shortName : event.folder
        var session = session(event.session) ?? AgentSession(id: event.session, folder: folder, state: state)
        if restarts || session.state.isLive != state.isLive { session.since = .now }
        session.folder = folder
        session.state = state
        if agent == .codex {
            session.turn = restarts || event.name == "SessionStart" ? event.turn : event.turn ?? session.turn
            context?.dismiss("notice-\(session.id)")
        }
        if agent == .codex || event.pid != nil { session.pid = event.pid }
        // A shared server can lose its unique terminal when another window opens.
        if agent == .codex || event.tty != nil { session.tty = event.tty }
        if agent == .codex || !event.ancestors.isEmpty { session.ancestors = event.ancestors }
        sessions.removeAll { $0.id == session.id }
        sessions.append(session)
        if sessions.count > Self.maximumSessions, let oldest = sessions.firstIndex(where: { !$0.state.isLive }) {
            sessions.remove(at: oldest)
        }
        refresh()
    }

    func removeDeadSessions() {
        if agent.asksAfterHook, !pending.isEmpty, isOutOfReach {
            drop()
            refresh()
        }
        for session in sessions {
            guard let pid = session.pid, kill(pid, 0) != 0, errno == ESRCH else { continue }
            drop(session.id)
            sessions.removeAll { $0.id == session.id }
            if agent == .codex { context?.dismiss("notice-\(session.id)") }
            refresh()
        }
    }

    func setConnected(_ connected: Bool) {
        disconnected = !connected
        if disconnected { reset() }
    }

    private func reset() {
        drop()
        sessions = []
        refresh()
        context?.dismissAll()
    }

    func stop() {
        reset()
        context = nil
    }

    // MARK: Island

    private func refresh() {
        guard let context else { return }
        if presented != question?.id {
            if let presented { context.dismiss("question-\(presented)") }
            presented = question?.id
            setVisible(false)
            if let question {
                context.present(.agentQuestion(question, model: self))
                context.expand(on: "question-\(question.id)")
                Feedback.play(.alert)
            } else {
                context.collapseIfIdle()
            }
        }
        if sessions.contains(where: \.state.isLive) {
            context.present(.agentSessions(self))
        } else {
            context.dismiss("sessions")
        }
    }

    private func alert(_ id: String) {
        guard let session = session(id) else { return }
        context?.present(.agentNotice(session, model: self))
        Feedback.play(.alert)
    }

    /// Answers count only once the card has been on screen for a moment.
    func setVisible(_ visible: Bool) {
        readiness?.cancel()
        isAnswerable = false
        guard visible else { return }
        readiness = Task { [weak self] in
            try? await Task.sleep(for: AnswerButton.delay)
            guard !Task.isCancelled else { return }
            withAnimation(.smooth) { self?.isAnswerable = true }
        }
    }

    func answerFromKeyboard(_ answer: AgentAnswer) {
        guard isAnswerable, !isLocked(), let question, case .permission = question.kind else { return }
        Feedback.play(.tick)
        self.answer(question.id, with: answer)
    }
}
