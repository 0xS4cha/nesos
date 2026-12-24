import AppKit
import NesosAPI
import NesosKit
import SwiftUI

extension IslandActivity {
    static func agentSessions(_ model: AgentModel) -> Self {
        let count = model.sessions.count
        return IslandActivity(key: "sessions", priority: .normal, accent: model.agent.tint, compactWidth: 110) {
            AgentLeading(model: model)
        } trailing: {
            AgentTrailing(model: model)
        } expanded: {
            AgentPage(model: model)
        }
        .bubble { AgentGlyph(agent: model.agent, isActive: true).frame(width: 17, height: 17) }
        .peek { Text(verbatim: model.ordered.filter(\.state.isLive).map { model.label(for: $0) }.joined(separator: ", ")) }
        .mood(model.sessions.contains { $0.state == .working } ? .typing : nil)
        .hiddenOnLockScreen()
        .fitted(to: AgentPage.height(for: count))
    }

    static func agentNotice(_ session: AgentSession, model: AgentModel) -> Self {
        let tint = session.state.tint(of: model.agent)
        return IslandActivity(
            key: "notice-\(session.id)", priority: .critical, lifetime: .transient(.seconds(5)), accent: tint, compactWidth: 110
        ) {
            AgentGlyph(agent: model.agent, tint: tint).frame(width: 18, height: 18)
        } trailing: {
            session.state.label
        } expanded: {
            AgentPage(model: model)
        }
        .bubble { AgentGlyph(agent: model.agent, tint: tint).frame(width: 17, height: 17) }
        .peek { Text(verbatim: model.label(for: session)) }
        .announcing()
        .mood(session.state.mood)
        .hiddenOnLockScreen()
    }

    static func agentQuestion(_ question: AgentQuestion, model: AgentModel) -> Self {
        let folder = model.session(question.session).map { model.label(for: $0) } ?? model.agent.shortName
        return IslandActivity(key: "question-\(question.id)", priority: .critical, accent: model.agent.tint, compactWidth: 110) {
            AgentGlyph(agent: model.agent).frame(width: 18, height: 18)
        } trailing: {
            Text("Needs you")
        } expanded: {
            AgentQuestionCard(question: question, folder: folder, model: model).id(question.id)
        }
        .bubble { AgentGlyph(agent: model.agent).frame(width: 17, height: 17) }
        .peek { Text(verbatim: folder) }
        .announcing()
        .mood(.asking)
        .hiddenOnLockScreen()
    }
}

extension AgentSession.State {
    var mood: CompanionMood? {
        switch self {
        case .waiting: .asking
        case .working: .typing
        case .failed: .hiding
        case .done: .cheering
        case .idle: nil
        }
    }

    func tint(of agent: CodingAgent) -> Color {
        switch self {
        case .waiting, .working: agent.tint
        case .failed: .red
        case .done: .green
        case .idle: .gray
        }
    }

    var label: Text {
        switch self {
        case .waiting: Text("Needs you")
        case .working: Text("Working")
        case .failed: Text("Failed")
        case .done: Text("Done")
        case .idle: Text("Idle")
        }
    }
}

private struct AgentLeading: View {
    let model: AgentModel

    var body: some View {
        let live = model.ordered.filter(\.state.isLive)
        HStack(spacing: 7) {
            AgentGlyph(agent: model.agent, isActive: live.contains { $0.state == .working }).frame(width: 18, height: 18)
            if live.count > 1 { Text(verbatim: "\(live.count)") }
        }
    }
}

private struct AgentTrailing: View {
    let model: AgentModel

    var body: some View {
        if model.sessions.contains(where: { $0.state == .waiting }) {
            Text("Needs you")
        } else {
            TwinklingStars(tint: model.agent.tint).frame(width: 34, height: 18)
        }
    }
}

struct AgentPage: View {
    let model: AgentModel

    static func height(for count: Int) -> CGFloat {
        CardHeight.list(count, rowHeight: 40, spacing: 4, padding: 2)
    }

    var body: some View {
        let sessions = model.ordered
        if sessions.isEmpty {
            EmptyPage(systemImage: model.agent.symbol, text: "No \(model.agent.name) session")
        } else if sessions.count == 1 {
            SessionRow(model: model, session: sessions[0], isLarge: true)
                .frame(maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(sessions) { SessionRow(model: model, session: $0, isLarge: false) }
                }
            }
            .scrollIndicators(.never)
            .animation(.snappy, value: sessions.map(\.id))
        }
    }
}

private struct SessionRow: View {
    let model: AgentModel
    private var agent: CodingAgent { model.agent }
    let session: AgentSession
    let isLarge: Bool

    @State private var isHovering = false

    var body: some View {
        let canShow = TerminalFocus.app(for: session) != nil
        HStack(spacing: isLarge ? 14 : 11) {
            AgentGlyph(agent: agent, isActive: session.state == .working, tint: session.state.tint(of: agent))
                .frame(width: isLarge ? 28 : 17, height: isLarge ? 28 : 17)
                .frame(width: isLarge ? 54 : 30, height: isLarge ? 54 : 30)
                .background(session.state.tint(of: agent).opacity(0.16), in: .rect(cornerRadius: isLarge ? 16 : 9, style: .continuous))
            VStack(alignment: .leading, spacing: isLarge ? 3 : 0) {
                Text(verbatim: model.label(for: session))
                    .font(.system(size: isLarge ? 17 : 13, weight: .semibold))
                    .lineLimit(1)
                HStack(spacing: 5) {
                    session.state.label
                    if session.state.isLive { Text(session.since, style: .timer).monospacedDigit() }
                }
                .font(.system(size: isLarge ? 13 : 11))
                .foregroundStyle(session.state == .waiting ? AnyShapeStyle(agent.tint) : AnyShapeStyle(.ink(.soft)))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if session.state == .working {
                TwinklingStars(tint: agent.tint).frame(width: isLarge ? 46 : 32, height: isLarge ? 26 : 18)
            }
            if canShow {
                RoundButton(systemImage: "arrow.up.right", help: agent == .codex ? "Show session" : "Show its terminal", size: isLarge ? 30 : 24) {
                    TerminalFocus.show(session, agent: agent)
                }
            }
        }
        .padding(.horizontal, isLarge ? 0 : 6)
        .frame(height: isLarge ? 60 : 40)
        .background(.surface(.card).opacity(isHovering && canShow && !isLarge ? 1 : 0), in: .rect(cornerRadius: Corner.card, style: .continuous))
        .contentShape(.rect)
        .onHover { isHovering = $0 }
        .onTapGesture { if canShow { TerminalFocus.show(session, agent: agent) } }
    }
}

struct AgentQuestionCard: View {
    let question: AgentQuestion
    let folder: String
    let model: AgentModel

    @State private var shortcuts = AnswerShortcuts()

    var body: some View {
        Group {
            switch question.kind {
            case .permission(let tool, let details, let rules):
                PermissionCard(agent: model.agent, tool: tool, details: details, rules: rules, folder: folder, isReady: model.isAnswerable, answer: answer)
            case .choices(let choices, let input):
                ChoicesCard(agent: model.agent, choices: choices, folder: folder, isReady: model.isAnswerable) { answers in
                    answer(answers.map { .choices(AgentChoice.answered(input, with: $0)) })
                }
            case .plan(let plan):
                PlanCard(agent: model.agent, plan: plan, folder: folder, session: model.session(question.session)) { answer(nil) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            model.setVisible(true)
            guard AgentFeature.usesShortcuts(model.agent).value, case .permission = question.kind else { return }
            shortcuts.start { [model] allows in model.answerFromKeyboard(allows ? .allow : .deny) }
        }
        .onDisappear {
            shortcuts.stop()
            if model.question?.id == question.id { model.setVisible(false) }
        }
    }

    private func answer(_ answer: AgentAnswer?) {
        if let answer { model.answer(question.id, with: answer) } else { model.leave(question.id) }
    }
}

private struct CardHeader<Accessory: View>: View {
    let agent: CodingAgent
    let title: String
    let leave: () -> Void
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(spacing: 9) {
            AgentGlyph(agent: agent).frame(width: 18, height: 18)
            Text(verbatim: title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 8)
            accessory
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.ink(.quiet))
            RoundButton(systemImage: "xmark", help: "Answer in the terminal", size: 22, action: leave)
        }
    }
}

private struct CardText: View {
    let lines: [ToolDetail]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if line.kind == .added || line.kind == .removed {
                            Text(verbatim: line.kind == .added ? "+" : "−").foregroundStyle(line.color)
                        }
                        Text(verbatim: line.text.isEmpty ? " " : line.text)
                            .foregroundStyle(line.color)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 10)
                    .background(line.background)
                }
            }
            .font(.system(size: 12).monospaced())
            .padding(.vertical, 7)
        }
        .scrollIndicators(.visible)
        .background(.surface(.card))
        .clipShape(.rect(cornerRadius: Corner.row, style: .continuous))
    }
}

private extension ToolDetail {
    var color: AnyShapeStyle {
        switch kind {
        case .plain: AnyShapeStyle(.ink(.strong))
        case .note: AnyShapeStyle(.ink(.quiet))
        case .added: AnyShapeStyle(Color(red: 0.55, green: 0.9, blue: 0.6))
        case .removed: AnyShapeStyle(Color(red: 1, green: 0.58, blue: 0.55))
        }
    }

    var background: Color {
        switch kind {
        case .plain, .note: .clear
        case .added: .green.opacity(0.14)
        case .removed: .red.opacity(0.14)
        }
    }
}

private struct PermissionCard: View {
    let agent: CodingAgent
    let tool: String
    let details: [ToolDetail]
    let rules: [PermissionRule]
    let folder: String
    let isReady: Bool
    let answer: (AgentAnswer?) -> Void

    @State private var isChoosingRule = false
    @State private var isRuleReady = false

    private var hasShortcuts: Bool { AgentFeature.usesShortcuts(agent).value && !isChoosingRule }

    var body: some View {
        VStack(spacing: 8) {
            CardHeader(agent: agent, title: "\(folder) · \(tool)") { answer(nil) } accessory: {
                if isChoosingRule {
                    Text("Won't ask again for")
                } else if details.count > 3 {
                    Text("\(details.count) lines")
                }
            }
            CardText(lines: isChoosingRule ? ruleLines : details)
            HStack(spacing: 8) {
                if isChoosingRule {
                    AnswerButton("Back", isReady: true) { isChoosingRule = false }
                    AnswerButton("Always allow", isProminent: true, isReady: isRuleReady) { answer(.alwaysAllow(rules.map(\.entry))) }
                } else {
                    AnswerButton("Deny", shortcut: hasShortcuts ? AnswerShortcuts.deny : nil, isReady: isReady) { answer(.deny) }
                    if !rules.isEmpty {
                        AnswerButton("Always…", isReady: isReady) { isChoosingRule = true }
                            .frame(width: 96)
                    }
                    AnswerButton("Allow", shortcut: hasShortcuts ? AnswerShortcuts.allow : nil, isProminent: true, isReady: isReady) {
                        answer(.allow)
                    }
                }
            }
        }
        .task(id: isChoosingRule) {
            isRuleReady = false
            guard isChoosingRule else { return }
            try? await Task.sleep(for: AnswerButton.delay)
            if !Task.isCancelled { isRuleReady = true }
        }
    }

    private var ruleLines: [ToolDetail] {
        rules.flatMap { rule in
            rule.names.map { ToolDetail(kind: .plain, text: $0) } + [ToolDetail(kind: .note, text: place(rule.destination))]
        }
    }

    private func place(_ destination: String) -> String {
        switch destination {
        case "session": String(localized: "Until this session ends")
        case "localSettings": String(localized: "In this project, for you")
        case "projectSettings": String(localized: "In this project, for everyone")
        case "userSettings": String(localized: "In all your projects")
        default: destination
        }
    }
}

private struct ChoicesCard: View {
    let agent: CodingAgent
    let choices: [AgentChoice]
    let folder: String
    let isReady: Bool
    let finish: ([(question: String, labels: [String])]?) -> Void

    @State private var step = 0
    @State private var stepped = Date.distantPast
    @State private var picked: Set<Int> = []
    @State private var answers: [(question: String, labels: [String])] = []

    var body: some View {
        let choice = choices[step]
        VStack(alignment: .leading, spacing: 7) {
            CardHeader(agent: agent, title: folder) { finish(nil) } accessory: {
                if choices.count > 1 { Text(verbatim: "\(step + 1)/\(choices.count)") }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    Text(verbatim: Invisibles.reveal(choice.question))
                        .font(.system(size: 13, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                        ForEach(Array(choice.options.enumerated()), id: \.offset) { index, option in
                            optionButton(option, isPicked: picked.contains(index)) { pick(index, in: choice) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.visible)
            if choice.allowsSeveral {
                AnswerButton("Confirm", isProminent: true, isReady: isReady && !picked.isEmpty) { confirm(choice) }
            }
        }
        .animation(.snappy, value: step)
    }

    private func optionButton(_ option: AgentChoice.Option, isPicked: Bool, action: @escaping () -> Void) -> some View {
        Button {
            guard isReady, !ScreenLock.isLocked else { return }
            Feedback.play(.tick)
            action()
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: Invisibles.reveal(option.label)).font(.system(size: 12, weight: .semibold)).lineLimit(2)
                if !option.description.isEmpty {
                    Text(verbatim: Invisibles.reveal(option.description))
                        .font(.system(size: 10))
                        .foregroundStyle(isPicked ? AnyShapeStyle(.black.opacity(0.6)) : AnyShapeStyle(.ink(.quiet)))
                        .lineLimit(2)
                }
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(isPicked ? .black : .white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .background(isPicked ? AnyShapeStyle(.white) : AnyShapeStyle(.surface(.control)), in: .rect(cornerRadius: Corner.row, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .opacity(isReady ? 1 : 0.45)
        .help(Invisibles.reveal(option.description))
    }

    private func pick(_ index: Int, in choice: AgentChoice) {
        // A double click must not answer the next question too.
        guard Date.now.timeIntervalSince(stepped) > 0.5 else { return }
        if choice.allowsSeveral {
            picked.formSymmetricDifference([index])
        } else {
            picked = [index]
            confirm(choice)
        }
    }

    private func confirm(_ choice: AgentChoice) {
        answers.append((choice.question, picked.sorted().map { choice.options[$0].label }))
        picked = []
        stepped = .now
        if step + 1 < choices.count { step += 1 } else { finish(answers) }
    }
}

private struct PlanCard: View {
    let agent: CodingAgent
    let plan: String
    let folder: String
    let session: AgentSession?
    let leave: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            CardHeader(agent: agent, title: folder, leave: leave) { Text("Plan to approve") }
            CardText(lines: Invisibles.reveal(plan).split(separator: "\n", omittingEmptySubsequences: false)
                .map { ToolDetail(kind: .plain, text: String($0)) })
            AnswerButton("Answer in the terminal", isProminent: true, isReady: true) {
                if let session { TerminalFocus.show(session, agent: .claude) }
                leave()
            }
        }
    }
}
