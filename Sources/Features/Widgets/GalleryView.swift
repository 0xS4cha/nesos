import AppKit
import NesosKit
import SwiftUI

struct GalleryView: View {
    let model: WidgetsModel
    let close: () -> Void

    @State private var widgets: [GalleryWidget]?
    @State private var failure: String?
    @State private var search = ""
    @State private var category: String?
    @State private var review: Review?

    struct Review {
        let widget: GalleryWidget
        let script: Data
        let changes: [ScriptChange]
        let isUpdate: Bool
    }

    var body: some View {
        VStack(spacing: 0) {
            if let review {
                ReviewView(review: review, failure: failure) {
                    self.review = nil
                    failure = nil
                } install: {
                    install(review)
                }
            } else {
                list
            }
        }
        .frame(width: 560, height: 480)
        .task { await load() }
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Discover Widgets").font(.title3.weight(.semibold))
                Spacer()
                Picker("Category", selection: $category) {
                    Text("All").tag(String?.none)
                    ForEach(Set((widgets ?? []).map(\.category)).sorted(), id: \.self) { category in
                        Text(verbatim: GalleryWidget.title(ofCategory: category)).tag(Optional(category))
                    }
                }
                .labelsHidden()
                .fixedSize()
                TextField("Search", text: $search).textFieldStyle(.roundedBorder).frame(width: 170)
            }
            .padding(16)
            Group {
                if let widgets {
                    let found = widgets.filter { $0.matches(search) && (category == nil || $0.category == category) }
                    if found.isEmpty {
                        Text("Nothing found.").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        List(found) { row($0) }
                    }
                } else if failure == nil {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Button("Try Again") { Task { await load() } }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            if let failure { Text(verbatim: failure).font(.callout).foregroundStyle(.red).padding(8) }
            Divider()
            HStack {
                Link("Propose a widget", destination: WidgetGallery.page)
                Spacer()
                Button("Done", action: close).keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
    }

    private func row(_ widget: GalleryWidget) -> some View {
        let tint = widget.color?.tint ?? .gray
        let card = widget.card()
        return HStack(spacing: 12) {
            Image(systemName: Symbol.valid(widget.icon) ?? "curlybraces")
                .foregroundStyle(tint == .white ? .primary : tint)
                .frame(width: 34, height: 34)
                .background(.quaternary, in: .rect(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: card.name).fontWeight(.semibold)
                    Text("by \(widget.author)").font(.caption).foregroundStyle(.secondary)
                }
                Text(verbatim: card.description).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                let missing = widget.missingTools
                if !missing.isEmpty {
                    Text("Needs \(missing.formatted(.list(type: .and)))").font(.caption).foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 8)
            switch model.standing(of: widget) {
            case .none: Button("View") { Task { await open(widget) } }
            case .current: Text("Installed").font(.callout).foregroundStyle(.secondary)
            case .outdated, .edited: Button("Update…") { Task { await open(widget) } }
            }
        }
        .padding(.vertical, 5)
    }

    private func load() async {
        failure = nil
        do throws(GalleryFailure) { widgets = try await model.gallery.list() } catch { failure = error.message }
    }

    private func open(_ widget: GalleryWidget) async {
        failure = nil
        do throws(GalleryFailure) {
            let script = try await model.gallery.script(of: widget)
            let isUpdate = model.standing(of: widget) != .none
            let old = isUpdate ? model.source(of: widget.file) : nil
            review = Review(
                widget: widget, script: script,
                changes: ScriptChange.between(old, String(decoding: script, as: UTF8.self)), isUpdate: isUpdate
            )
        } catch {
            failure = error.message
        }
    }

    private func install(_ review: Review) {
        do {
            try model.install(review.widget, script: review.script)
            self.review = nil
            failure = nil
        } catch {
            failure = (error as? GalleryFailure)?.message ?? error.localizedDescription
        }
    }
}

private struct ReviewView: View {
    let review: GalleryView.Review
    let failure: String?
    let back: () -> Void
    let install: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: review.widget.card().name).font(.title3.weight(.semibold))
                if review.isUpdate {
                    Text("What changes in your copy, your own edits included.").foregroundStyle(.secondary)
                } else {
                    Text("This is all the code it runs. It stays off until you turn it on.").foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(review.changes) { change in
                        Text(verbatim: prefix(change.kind) + Invisibles.reveal(change.text))
                            .foregroundStyle(change.kind == .same ? .primary : change.kind == .added ? Color.green : .red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 1)
                    }
                }
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .padding(12)
            }
            .background(.quaternary.opacity(0.5))
            if let failure { Text(verbatim: failure).font(.callout).foregroundStyle(.red).padding(8) }
            Divider()
            HStack {
                Button("Back", action: back).keyboardShortcut(.cancelAction)
                Spacer()
                Button(review.isUpdate ? "Update" : "Install", action: install).buttonStyle(.borderedProminent)
            }
            .padding(12)
        }
    }

    private func prefix(_ kind: ScriptChange.Kind) -> String {
        switch kind {
        case .same: review.isUpdate ? "  " : ""
        case .added: "+ "
        case .removed: "- "
        }
    }
}
