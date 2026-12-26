import AppKit
import NesosKit
import SwiftUI

/// Settings › Widgets: find them, install them, set them up.
struct HubView: View {
    let model: WidgetsModel
    let host: FeatureHost
    let feature: FeatureID

    enum Tab: Hashable { case discover, installed }
    enum Screen: Equatable {
        case list
        /// By file name, installed or not.
        case widget(String)
        case code(CodeReview)
    }

    /// The same link opened twice, such as with a double click, is two requests.
    private struct Linked: Equatable {
        let widget: String
        let request = UUID()
    }

    @Environment(\.foundSetting) private var foundSetting
    @State private var tab = Tab.discover
    @State private var screen = Screen.list
    @State private var search = ""
    @State private var category: String?
    @State private var failure: String?
    /// The widget a link asks for, until it is found.
    @State private var linked: Linked?
    @State private var isMissing = false
    /// A site chooses when its link opens this window: a click already on its way must not land on Install.
    @State private var isShielded = false

    var body: some View {
        ZStack {
            switch screen {
            case .list: list.transition(.move(edge: .leading).combined(with: .opacity))
            case .widget(let file):
                WidgetDetail(model: model, host: host, feature: feature, file: file, go: go) { go(.list) }
                    .id(file)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .code(let review):
                CodeView(review: review, model: model) { go(.widget(review.widget.file)) }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .allowsHitTesting(!isShielded)
        .task(id: linked) { await openLinked() }
        .task {
            model.scan()
            await load()
        }
        .task {
            while !Task.isCancelled {
                model.scan()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onChange(of: host.settingsRequest, initial: true) { _, request in
            guard let request, request.feature == feature else { return }
            if request.isFromLink {
                tab = .discover
                screen = .list
                isShielded = true
                isMissing = false
                linked = request.item.map { Linked(widget: $0) }
            } else if let item = request.item {
                tab = .installed
                screen = .widget(item)
            } else {
                tab = .discover
                screen = .list
            }
            host.settingsRequest = nil
        }
        .onChange(of: foundSetting, initial: true) { _, found in
            guard let found else { return }
            screen = .list
            tab = found.name == String(localized: "Discover") ? .discover : .installed
        }
    }

    private func go(_ next: Screen) {
        isMissing = false
        withAnimation(.smooth(duration: 0.25)) { screen = next }
    }

    private func openLinked() async {
        guard let id = linked?.widget else { return }
        if model.file(ofWidget: id) == nil { await load() }
        guard !Task.isCancelled else { return }
        let file = model.file(ofWidget: id)
        if let file { go(.widget(file)) }
        // Without the list, the page already says that the gallery is out of reach.
        isMissing = file == nil && model.listed != nil
        try? await Task.sleep(for: .seconds(0.7))
        guard !Task.isCancelled else { return }
        isShielded = false
        linked = nil
    }

    private func load() async {
        failure = nil
        do throws(GalleryFailure) { try await model.loadGallery() } catch {
            // SwiftUI can start a view's task twice and cancel the first one: that says nothing about the gallery.
            if !Task.isCancelled { failure = error.message }
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker("Show", selection: $tab) {
                    Text("Discover").tag(Tab.discover)
                    Text("Installed (\(model.scripts.count))").tag(Tab.installed)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                if tab == .discover {
                    TextField("Search", text: $search).textFieldStyle(.roundedBorder).frame(width: 180)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 12)
            .padding(.bottom, 8)
            if isMissing {
                Label("This widget is not in the gallery.", systemImage: "questionmark.circle")
                    .foregroundStyle(.orange)
                    .padding(.bottom, 8)
            }
            switch tab {
            case .discover: discover
            case .installed: InstalledList(model: model, host: host, feature: feature) { go(.widget($0)) }
            }
        }
    }

    @ViewBuilder
    private var discover: some View {
        if let widgets = model.listed {
            let categories = Set(widgets.map(\.category)).sorted()
            let found = widgets.filter { $0.matches(search) && (category == nil || $0.category == category) }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 6) {
                        CategoryChip(title: String(localized: "All"), isOn: category == nil) { category = nil }
                        ForEach(categories, id: \.self) { name in
                            CategoryChip(title: GalleryWidget.title(ofCategory: name), isOn: category == name) { category = name }
                        }
                    }
                    if found.isEmpty {
                        Text("Nothing found.").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 60)
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 14) {
                        ForEach(found) { widget in
                            Button { go(.widget(widget.file)) } label: { WidgetCard(widget: widget, standing: model.standing(of: widget)) }
                                .buttonStyle(PressStyle())
                        }
                    }
                    HStack(spacing: 4) {
                        Text("Made one yourself?")
                        Link("Propose a widget", destination: WidgetGallery.page)
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 8)
                .animation(.smooth(duration: 0.2), value: found.map(\.id))
            }
        } else if let failure {
            VStack(spacing: 10) {
                Image(systemName: "wifi.slash").font(.system(size: 28)).foregroundStyle(.secondary)
                Text(verbatim: failure)
                Button("Try Again") { Task { await load() } }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct CategoryChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.callout.weight(isOn ? .semibold : .regular))
                .foregroundStyle(isOn ? Color.white : .primary)
                .padding(.horizontal, 11)
                .frame(height: 24)
                .background(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Black and white like the island, whatever the look of Settings.
struct IslandSample<Content: View>: View {
    var radius: CGFloat = 18
    @ViewBuilder let content: Content

    var body: some View {
        content
            .foregroundStyle(.white)
            .background(.black, in: .rect(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.1)))
            .environment(\.colorScheme, .dark)
    }
}

private struct WidgetCard: View {
    let widget: GalleryWidget
    let standing: WidgetsModel.Standing

    @State private var isHovering = false

    var body: some View {
        let card = widget.card()
        VStack(alignment: .leading, spacing: 8) {
            IslandSample(radius: 14) {
                Group {
                    if let example = widget.example() {
                        WidgetTile(content: example, name: card.name, size: .wide)
                    } else {
                        Image(systemName: Symbol.valid(widget.icon) ?? "curlybraces")
                            .font(.system(size: 26))
                            .foregroundStyle(widget.color?.tint ?? .white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(height: 78)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: card.name).font(.headline).lineLimit(1)
                    Spacer(minLength: 4)
                    badge
                }
                Text(verbatim: card.description)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2, reservesSpace: true)
            }
            .padding(.horizontal, 4)
        }
        .padding(8)
        .background(.quaternary.opacity(isHovering ? 0.9 : 0.45), in: .rect(cornerRadius: 20, style: .continuous))
        .contentShape(.rect)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }

    @ViewBuilder
    private var badge: some View {
        switch standing {
        case .current: Label("Installed", systemImage: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(.green)
        case .outdated, .edited: Text("Update").font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
        case .none:
            if let tool = widget.missingTools.first {
                Text("Needs \(tool)").font(.caption).foregroundStyle(.orange).lineLimit(1)
            }
        }
    }
}

private struct InstalledList: View {
    let model: WidgetsModel
    let host: FeatureHost
    let feature: FeatureID
    let open: (String) -> Void

    @State private var failure: String?

    var body: some View {
        let isOn = host.isEnabled(feature)
        let community = model.scripts.filter { model.installed[$0.id] != nil }
        let own = model.scripts.filter { model.installed[$0.id] == nil }
        Form {
            Section {
                Toggle(isOn: Binding { isOn } set: { host.setEnabled(feature, $0) }) {
                    Text("Widgets in the island")
                    Text("Off, no script runs.")
                }
            }
            if !community.isEmpty {
                Section { ForEach(community) { row($0) } } header: { Text("From the community").findable("From the community") }
            }
            Section("Yours") {
                ForEach(own) { row($0) }
                LabeledContent {
                    Button("Open Folder") { model.openFolder() }
                    Button("Add the Example") {
                        do {
                            try model.addExample()
                            host.setEnabled(feature, true)
                            failure = nil
                        } catch {
                            failure = error.localizedDescription
                        }
                    }
                } label: {
                    Text("Write your own")
                    if let failure { Text(verbatim: failure).foregroundStyle(.red) }
                }
                .findable("Write your own")
                LabeledContent("Guide") {
                    Link("Keys and examples", destination: URL(string: "https://github.com/0xS4cha/nesos/blob/main/docs/widgets.md")!)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ script: WidgetScript) -> some View {
        let card = model.library.cards[script.id]
        let hasUpdate = model.listed?.first { $0.file == script.id }.map { [.outdated, .edited].contains(model.standing(of: $0)) } ?? false
        return HStack(spacing: 10) {
            Button { open(script.id) } label: {
                HStack(spacing: 10) {
                    Image(systemName: Symbol.valid(card?.icon ?? model.states[script.id]?.content?.icon) ?? "curlybraces")
                        .foregroundStyle(card?.color.map { $0 == .white ? .primary : $0.tint } ?? .secondary)
                        .frame(width: 30, height: 30)
                        .background(.quaternary, in: .rect(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: card?.card().name ?? script.id)
                        if !script.isExecutable {
                            Text("Not executable. In Terminal: chmod +x, then this file.").font(.caption).foregroundStyle(.secondary)
                        } else if let problem = model.states[script.id]?.failure {
                            Text(verbatim: problem.message).font(.caption).foregroundStyle(.red).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 8)
                    if hasUpdate { Text("Update").font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor) }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            ActiveToggle(model: model, script: script).labelsHidden()
            Button { open(script.id) } label: { Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary) }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
        }
    }
}

struct ActiveToggle: View {
    let model: WidgetsModel
    let script: WidgetScript

    var body: some View {
        let isOn = model.active.contains(script.id)
        let isFull = !isOn && !model.canTurnOnMore
        Toggle("On", isOn: Binding { isOn } set: { model.setActive(script.id, $0) })
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(!script.isExecutable || isFull)
            .help(isFull ? "8 widgets are already on: turn one off first." : "Show in the island")
    }
}
