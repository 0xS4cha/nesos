import AppKit
import NesosKit
import SwiftUI

/// One widget: what it looks like, what it uses, and once installed, its options.
struct WidgetDetail: View {
    let model: WidgetsModel
    let host: FeatureHost
    let feature: FeatureID
    let file: String
    let go: (HubView.Screen) -> Void
    let back: () -> Void

    @AppStorage(IslandSettings.home.key) private var home = IslandSettings.home.defaultValue
    @AppStorage(IslandSettings.hiddenPages.key) private var hiddenPages = IslandSettings.hiddenPages.defaultValue
    @AppStorage(IslandSettings.shownPages.key) private var shownPages = IslandSettings.shownPages.defaultValue
    @State private var isWorking = false
    @State private var failure: String?
    @State private var isRemoving = false

    private var listed: GalleryWidget? { model.listed?.first { $0.file == file } }
    private var script: WidgetScript? { model.scripts.first { $0.id == file } }
    private var isFromGallery: Bool { model.installed[file] != nil }
    /// A script of the user with the same name is not this widget.
    private var widget: GalleryWidget? {
        script == nil ? listed : isFromGallery ? model.library.cards[file] ?? listed : nil
    }
    private var tileID: String { "widgets/\(file)" }

    var body: some View {
        let state = model.states[file]
        let isActive = model.active.contains(file) && script != nil
        VStack(spacing: 0) {
            HStack {
                Button(action: back) { Label("Widgets", systemImage: "chevron.left") }.keyboardShortcut(.cancelAction)
                Spacer()
                if script == nil, widget?.example() != nil {
                    Text("With example data.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            // Out of the form: it stays in sight while its options change.
            sample(live: isActive ? state : nil).padding(.horizontal, 28)
            Form {
                Section { summary(isActive: isActive) }
                if script != nil, isActive, !host.isEnabled(feature) {
                    Section {
                        LabeledContent("Widgets are off in the island.") {
                            Button("Turn On") { host.setEnabled(feature, true) }
                        }
                    }
                }
                if script != nil { OptionSections(model: model, file: file) }
                if let widget { uses(widget) }
                if script != nil { manage }
            }
            .formStyle(.grouped)
        }
        .confirmationDialog("Remove this widget?", isPresented: $isRemoving) {
            Button("Move to Trash", role: .destructive, action: remove)
        } message: {
            Text("Its script goes to the Trash, and its settings are forgotten.")
        }
    }

    private func sample(live: WidgetsModel.State?) -> some View {
        IslandSample(radius: 24) {
            WidgetFace(
                content: live?.content ?? (live?.failure == nil ? widget?.example() : nil),
                failure: live?.failure, name: widget?.card().name ?? script?.name ?? file
            )
            // Nothing is downloaded for an example.
            .environment(\.widgetImages, live?.content == nil ? nil : model.imageSource(of: file))
            .allowsHitTesting(false)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(height: 172)
        }
        .opacity(script == nil || live != nil ? 1 : 0.5)
    }

    @ViewBuilder
    private func summary(isActive: Bool) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: widget?.card().name ?? file).font(.title3.weight(.semibold))
                if let widget {
                    Text("by \(widget.author)").font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let script {
                ActiveToggle(model: model, script: script).labelsHidden()
            } else if widget != nil {
                Button(action: install) {
                    Group {
                        if isWorking { ProgressView().controlSize(.small) } else { Text("Install") }
                    }
                    .frame(minWidth: 60)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isWorking)
            } else {
                Text("Could not reach the gallery.").foregroundStyle(.secondary)
            }
        }
        if let widget { Text(verbatim: widget.card().description).foregroundStyle(.secondary) }
        if let listed, isFromGallery, [.outdated, .edited].contains(model.standing(of: listed)) {
            LabeledContent("A new version is available.") {
                Button("See What Changes") { Task { await openCode(of: listed, isUpdate: true) } }
            }
        }
        if script != nil, isActive, host.isEnabled(feature) {
            homeRow
            desktopRow
            Toggle(isOn: Binding { model.pinned == file } set: { model.setPinned($0 ? file : nil) }) {
                Text("In the closed island")
                Text("Its value stays beside the notch when nothing else is going on. One widget at a time.")
            }
            if model.states[file]?.content?.alerts != nil || model.muted.contains(file) {
                Toggle(isOn: Binding { !model.muted.contains(file) } set: { model.setMuted(file, !$0) }) {
                    Text("Alerts")
                    Text("The island shows a line for a moment when something new happens.")
                }
            }
        }
        if let failure { Text(verbatim: failure).foregroundStyle(.red) }
    }

    @ViewBuilder
    private var homeRow: some View {
        let available = host.availableTiles
        let pages = PageArrangement(order: "", hidden: hiddenPages, shown: shownPages)
        let isOn = pages.isVisible(PageArrangement.home)
        // Turning the page on for one widget must not bring the default blocks along.
        let board = HomeBoard(isOn || home != IslandSettings.home.defaultValue ? home : "")
        let isPlaced = isOn && board.places(available: available).contains { $0.id == tileID }
        LabeledContent {
            if isPlaced {
                Button("Remove") { home = board.removing(tileID, available: available).text }
            } else {
                Button("Add") {
                    let all = available.union([tileID])
                    if let next = board.places(available: all).contains(where: { $0.id == tileID }) ? board : board.adding(tileID, available: all) {
                        home = next.text
                        var pages = pages
                        pages.setVisible(PageArrangement.home, true)
                        hiddenPages = PageArrangement.text(pages.hidden)
                        shownPages = PageArrangement.text(pages.shown)
                    } else {
                        failure = String(localized: "At a Glance is full: remove a block with its pencil first.")
                    }
                }
            }
        } label: {
            Text("Block in At a Glance")
            Text(isOn ? "Besides its own page." : "Besides its own page. Adding it turns At a Glance on.")
        }
    }

    private var desktopRow: some View {
        LabeledContent {
            if let place = model.desktop.place(of: file) {
                Picker("Size", selection: Binding { place.size } set: { model.desktop.resize(file, to: $0, area: NSScreen.with(id: place.screen)?.visibleFrame.size) }) {
                    ForEach(DesktopPlace.Size.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                Button("Remove") { model.desktop.remove(file) }
            } else {
                Button("Add") {
                    guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
                    model.desktop.add(file, screen: screen.id, area: screen.visibleFrame.size)
                }
            }
        } label: {
            Text("On the desktop")
            Text("Behind your windows. Drag it where you want, and right-click it for more.")
        }
    }

    @ViewBuilder
    private func uses(_ widget: GalleryWidget) -> some View {
        let missing = widget.missingTools
        Section("What it uses") {
            if let contacts = widget.contacts {
                if contacts.isEmpty {
                    Label("Calls no website", systemImage: "wifi.slash")
                } else {
                    Label { Text("Calls \(contacts.formatted(.list(type: .and)))") } icon: { Image(systemName: "network") }
                }
            }
            if !widget.requires.isEmpty {
                Label {
                    Text("Commands: \(widget.requires.formatted(.list(type: .and)))")
                    if !missing.isEmpty {
                        Text("Not on this Mac: \(missing.formatted(.list(type: .and)))").font(.caption).foregroundStyle(.orange)
                    }
                } icon: {
                    Image(systemName: "terminal")
                }
            }
            Label("Runs under your account, like in Terminal, but without the permissions you gave Nesos.", systemImage: "person.badge.shield.checkmark")
            HStack {
                Text("Declared by its author and read by someone before publication.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("See the Code") { Task { await openCode(of: widget, isUpdate: false) } }
            }
        }
    }

    private var manage: some View {
        Section {
            HStack {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([model.folder.appending(path: file)])
                }
                Spacer()
                Button("Remove…", role: .destructive) { isRemoving = true }
            }
        }
    }

    private func install() {
        guard let listed, !isWorking else { return }
        failure = nil
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let code = try await model.gallery.script(of: listed)
                try model.install(listed, script: code)
                if !host.isEnabled(feature) { host.setEnabled(feature, true) }
                Feedback.play(.tick)
                if !model.active.contains(file) {
                    failure = String(localized: "Installed, but 8 widgets are already on: turn one off first.")
                }
            } catch {
                failure = (error as? GalleryFailure)?.message ?? error.localizedDescription
            }
        }
    }

    private func openCode(of widget: GalleryWidget, isUpdate: Bool) async {
        failure = nil
        // What is on the disk is what runs, with the user's own edits.
        if !isUpdate, script != nil, let source = model.source(of: file) {
            go(.code(CodeReview(widget: widget, code: Data(source.utf8), changes: ScriptChange.between(nil, source), isUpdate: false, newContacts: [])))
            return
        }
        do throws(GalleryFailure) {
            let code = try await model.gallery.script(of: widget)
            // Without the card of the old version, nothing says what is new.
            let known = model.library.cards[file]?.contacts
            go(.code(CodeReview(
                widget: widget, code: code,
                changes: ScriptChange.between(isUpdate ? model.source(of: file) : nil, String(decoding: code, as: UTF8.self)),
                isUpdate: isUpdate, newContacts: isUpdate ? (widget.contacts ?? []).filter { known?.contains($0) == false } : []
            )))
        } catch {
            failure = error.message
        }
    }

    private func remove() {
        do {
            try model.remove(file)
            home = HomeBoard(home).removing(tileID, available: host.availableTiles).text
            back()
        } catch {
            failure = error.localizedDescription
        }
    }
}

struct CodeReview: Equatable {
    let widget: GalleryWidget
    let code: Data
    let changes: [ScriptChange]
    let isUpdate: Bool
    let newContacts: [String]
}

struct CodeView: View {
    let review: CodeReview
    let model: WidgetsModel
    let back: () -> Void

    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Button(action: back) { Label("Back", systemImage: "chevron.left") }.keyboardShortcut(.cancelAction)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: review.widget.card().name).font(.headline)
                    if review.isUpdate {
                        Text("What changes in your copy, your own edits included.").font(.callout).foregroundStyle(.secondary)
                    } else {
                        Text("This is all the code it runs.").font(.callout).foregroundStyle(.secondary)
                    }
                    if !review.newContacts.isEmpty {
                        Text("Now also calls \(review.newContacts.formatted(.list(type: .and)))").font(.callout).foregroundStyle(.orange)
                    }
                }
                Spacer(minLength: 8)
                if review.isUpdate { Button("Update", action: update).buttonStyle(.borderedProminent) }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            if let failure { Text(verbatim: failure).font(.callout).foregroundStyle(.red).padding(8) }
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
                .padding(14)
            }
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private func update() {
        do {
            try model.install(review.widget, script: review.code)
            back()
        } catch {
            failure = (error as? GalleryFailure)?.message ?? error.localizedDescription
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
