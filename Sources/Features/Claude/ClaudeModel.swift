import AppKit
import NesosAPI
import NesosKit
import SwiftUI

struct ClaudeSession: Identifiable, Equatable {
    enum State: Int {
        case waiting, working, failed, done, idle
        var isLive: Bool { self == .waiting || self == .working }
    }

    let id: String
    var folder: String
    var state: State
    var since = Date.now
    var pid: Int32?
    var tty: String?
    var ancestors: [Int32] = []
}

struct ClaudeQuestion: Identifiable {
    enum Kind: Equatable {
        case permission(tool: String, details: [ToolDetail], rules: [PermissionRule])
        case choices([ClaudeChoice], input: JSON)
        case plan(String)
    }

    let id: Int
    let session: String
    let kind: Kind
}

@MainActor
@Observable
final class ClaudeModel {
    enum Status: Equatable { case off, listening, failed(String) }

    private struct Pending {
        let session: String
        let answer: CheckedContinuation<ClaudeAnswer?, Never>
    }

    static let maximumSessions = 20
    static let maximumQuestions = 16

    var status = Status.off
    private(set) var sessions: [ClaudeSession] = []
    private(set) var questions: [ClaudeQuestion] = []
    private(set) var isAnswerable = false

    @ObservationIgnored var context: IslandContext?
    @ObservationIgnored var isLocked: () -> Bool = { ScreenLock.isLocked }
    @ObservationIgnored private var pending: [Int: Pending] = [:]
    @ObservationIgnored private var questionCount = 0
    @ObservationIgnored private var presented: Int?
    @ObservationIgnored private var readiness: Task<Void, Never>?

    /// One question at a time, oldest first, so a new one never takes the place of the one being read.
    var question: ClaudeQuestion? { questions.first }

    var ordered: [ClaudeSession] {
        sessions.sorted { ($0.state.rawValue, $1.since) < ($1.state.rawValue, $0.since) }
    }

    func session(_ id: String) -> ClaudeSession? { sessions.first { $0.id == id } }

    func receive(_ data: Data) async -> Data {
        guard context != nil, let event = ClaudeEvent(data), !event.isScripted else { return Data() }
        guard event.name == "PermissionRequest" else {
            handle(event)
            return Data()
        }
        guard let kind = Self.kind(of: event), pending.count < Self.maximumQuestions else {
            update(event, to: .waiting)
            alert(event.session)
            return Data()
        }
        return await ask(kind, event)?.output ?? Data()
    }

    static func kind(of event: ClaudeEvent) -> ClaudeQuestion.Kind? {
        switch event.tool {
        case nil: return nil
        case "AskUserQuestion": return ClaudeChoice.list(in: event.input).map { .choices($0, input: event.input) }
        case "ExitPlanMode": return .plan(event.input["plan"]?.string ?? "")
        case let tool?:
            return ToolDetail.lines(for: tool, input: event.input).map {
                .permission(tool: Invisibles.reveal(tool), details: $0, rules: event.suggestions.compactMap(PermissionRule.init))
            }
        }
    }

    private func ask(_ kind: ClaudeQuestion.Kind, _ event: ClaudeEvent) async -> ClaudeAnswer? {
        questionCount += 1
        let id = questionCount
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                pending[id] = Pending(session: event.session, answer: continuation)
                questions.append(ClaudeQuestion(id: id, session: event.session, kind: kind))
                update(event, to: .waiting)
            }
        } onCancel: {
            Task { @MainActor in self.answer(id, with: nil) }
        }
    }

    /// Without an answer, Claude Code goes on asking in the terminal.
    func answer(_ id: Int, with answer: ClaudeAnswer?) {
        guard let question = pending.removeValue(forKey: id) else { return }
        questions.removeAll { $0.id == id }
        if !isWaiting(question.session) { set(question.session, to: .working) }
        question.answer.resume(returning: answer)
        refresh()
    }

    /// Hides the question and leaves it to the terminal. Claude Code ends the hook once it is answered there.
    func leave(_ id: Int) {
        questions.removeAll { $0.id == id }
        refresh()
    }

    private func isWaiting(_ session: String) -> Bool { pending.values.contains { $0.session == session } }

    private func handle(_ event: ClaudeEvent) {
        switch event.name {
        case "SessionStart": update(event, to: .idle)
        case "UserPromptSubmit": update(event, to: .working, restarts: true)
        case "Stop", "StopFailure":
            drop(event.session)
            let wasLive = session(event.session)?.state.isLive ?? false
            update(event, to: event.name == "Stop" ? .done : .failed)
            if wasLive, ClaudeFeature.announcesEnd.value { alert(event.session) }
        case "Interrupt":
            drop(event.session)
            update(event, to: .idle)
        case "SessionEnd":
            drop(event.session)
            sessions.removeAll { $0.id == event.session }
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

    private func drop(_ session: String) {
        for (id, question) in pending where question.session == session { answer(id, with: nil) }
    }

    private func set(_ id: String, to state: ClaudeSession.State) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[index].state = state
    }

    private func update(_ event: ClaudeEvent, to state: ClaudeSession.State, restarts: Bool = false) {
        var session = session(event.session) ?? ClaudeSession(id: event.session, folder: event.folder, state: state)
        if restarts || session.state.isLive != state.isLive { session.since = .now }
        session.folder = event.folder
        session.state = state
        session.pid = event.pid ?? session.pid
        session.tty = event.tty ?? session.tty
        if !event.ancestors.isEmpty { session.ancestors = event.ancestors }
        sessions.removeAll { $0.id == session.id }
        sessions.append(session)
        if sessions.count > Self.maximumSessions, let oldest = sessions.firstIndex(where: { !$0.state.isLive }) {
            sessions.remove(at: oldest)
        }
        refresh()
    }

    func removeDeadSessions() {
        for session in sessions {
            guard let pid = session.pid, kill(pid, 0) != 0, errno == ESRCH else { continue }
            drop(session.id)
            sessions.removeAll { $0.id == session.id }
            refresh()
        }
    }

    func stop() {
        for id in pending.keys { answer(id, with: nil) }
        sessions = []
        context?.dismissAll()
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
                context.present(.claudeQuestion(question, model: self))
                context.expand(on: "question-\(question.id)")
                Feedback.play(.alert)
            } else {
                context.collapseIfIdle()
            }
        }
        if sessions.contains(where: \.state.isLive) {
            context.present(.claudeSessions(self))
        } else {
            context.dismiss("sessions")
        }
    }

    private func alert(_ id: String) {
        guard let session = session(id) else { return }
        context?.present(.claudeNotice(session, model: self))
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

    func answerFromKeyboard(_ answer: ClaudeAnswer) {
        guard isAnswerable, !isLocked(), let question, case .permission = question.kind else { return }
        Feedback.play(.tick)
        self.answer(question.id, with: answer)
    }
}
