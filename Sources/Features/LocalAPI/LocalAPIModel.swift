import AppKit
import NesosAPI
import NesosKit
import SwiftUI

struct ScriptItem: Equatable {
    enum State: Equatable {
        case message, waiting, running, progress(Double), succeeded, failed
    }

    var title: String
    var body: String?
    var icon: String
    var color: APIColor?
    var url: URL?
    var pid: Int32?
    var started = Date.now
    var state: State

    var isProgress: Bool { if case .progress = state { true } else { false } }
    var tint: Color { (color ?? .blue).tint }
}

@MainActor
@Observable
final class LocalAPIModel {
    enum Status: Equatable {
        case off, listening, failed(String)
    }

    static let capacity = 12

    var status = Status.off
    private(set) var items: [String: ScriptItem] = [:]
    @ObservationIgnored var context: IslandContext?
    @ObservationIgnored private var notificationCount = 0
    @ObservationIgnored private var questions: [String: Question] = [:]

    private struct Question {
        let id: String?
        let answer: CheckedContinuation<APIDecision?, Never>
    }

    static let maximumQuestions = 8

    func respond(to request: APIRequest) async -> APIResponse {
        request.command == .ask ? await ask(request) : handle(request)
    }

    var pendingQuestions: [String] { questions.keys.sorted() }

    private func ask(_ request: APIRequest) async -> APIResponse {
        if let error = iconError(request) { return error }
        guard let context else { return APIResponse(error: "The local API is off.") }
        guard questions.count < Self.maximumQuestions else { return APIResponse(error: "Too many questions at once.") }
        notificationCount += 1
        let key = "ask-\(notificationCount)"
        let decision = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                questions[key] = Question(id: request.id, answer: continuation)
                context.present(.question(request, key: key) { [weak self] in self?.answer(key, with: $0) })
                context.expand(on: key)
                Feedback.play(.alert)
            }
        } onCancel: {
            Task { @MainActor in self.answer(key, with: nil) }
        }
        return APIResponse(decision: decision)
    }

    func answer(_ key: String, with decision: APIDecision?) {
        guard let question = questions.removeValue(forKey: key) else { return }
        context?.dismiss(key)
        if questions.isEmpty { context?.collapseIfIdle() }
        question.answer.resume(returning: decision)
    }

    private func dropQuestions(of id: String?) {
        for (key, question) in questions where id == nil || question.id == id { answer(key, with: nil) }
    }

    private func iconError(_ request: APIRequest) -> APIResponse? {
        guard let icon = request.icon,
              NSImage(systemSymbolName: icon, accessibilityDescription: nil) == nil else { return nil }
        return APIResponse(error: "Unknown SF Symbol: \(icon)")
    }

    func handle(_ request: APIRequest) -> APIResponse {
        if let error = iconError(request) { return error }
        switch request.command {
        case .ping, .ask:
            break
        case .notify:
            notificationCount += 1
            let item = ScriptItem(title: request.title ?? "", body: request.body, icon: request.icon ?? "bell.fill",
                                  color: request.color, url: request.link, state: .message)
            context?.present(.script(item, key: "notify-\(notificationCount)", lifetime: .transient(.seconds(request.duration ?? 5))) { [weak self] key in
                self?.context?.dismiss(key)
            })
            Feedback.play(.alert)
        case .show, .progress:
            guard let id = request.id else { return APIResponse(error: "An id is missing.") }
            guard items[id] != nil || items.count < Self.capacity else {
                return APIResponse(error: "Too many activities at once (\(Self.capacity)). Dismiss one first.")
            }
            let old = items[id]
            let item = ScriptItem(
                title: request.title ?? old?.title ?? id,
                body: request.body ?? old?.body,
                icon: request.icon ?? old?.icon ?? "terminal.fill",
                color: request.color ?? old?.color,
                url: request.link ?? old?.url,
                pid: request.pid ?? old?.pid,
                started: old?.started ?? .now,
                state: request.command == .progress ? .progress(request.value ?? 0) : .running
            )
            guard item != old else { break }
            items[id] = item
            context?.present(.script(item, key: Self.key(id), lifetime: .persistent) { [weak self] _ in self?.dismiss(id) })
        case .finish:
            guard let id = request.id else { return APIResponse(error: "An id is missing.") }
            dropQuestions(of: id)
            let old = items.removeValue(forKey: id)
            let success = request.success ?? true
            let item = ScriptItem(
                title: request.title ?? old?.title ?? id,
                body: request.body ?? old?.body,
                icon: request.icon ?? (success ? "checkmark.circle.fill" : "xmark.octagon.fill"),
                color: request.color ?? (success ? .green : .red),
                url: request.link ?? old?.url,
                started: old?.started ?? .now,
                state: success ? .succeeded : .failed
            )
            context?.present(.script(item, key: Self.key(id), lifetime: .transient(.seconds(success ? 5 : 10))) { [weak self] _ in self?.dismiss(id) })
            Feedback.play(.alert)
        case .dismiss:
            if let id = request.id {
                dropQuestions(of: id)
                dismiss(id)
            }
        case .clear:
            clear()
        }
        return APIResponse()
    }

    func removeDeadProcesses() {
        for (id, item) in items {
            guard let pid = item.pid, kill(pid, 0) != 0, errno == ESRCH else { continue }
            dismiss(id)
        }
    }

    func clear() {
        items = [:]
        dropQuestions(of: nil)
        context?.dismissAll()
    }

    private func dismiss(_ id: String) {
        items[id] = nil
        context?.dismiss(Self.key(id))
    }

    private static func key(_ id: String) -> String { "item-\(id)" }
}

private extension APIRequest {
    var link: URL? { url.flatMap { URL(string: $0) } }
}

extension APIColor {
    var tint: Color {
        switch self {
        case .white: .white
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .mint: .mint
        case .teal: .teal
        case .cyan: .cyan
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        }
    }
}
