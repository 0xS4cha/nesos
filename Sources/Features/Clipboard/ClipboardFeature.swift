import AppKit
import ImageIO
import NesosKit
import SwiftUI

public final class ClipboardFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "clipboard",
        name: "Clipboard",
        systemImage: "doc.on.clipboard",
        summary: "Your last copied texts, images and files, to copy again in one click.",
        category: .files,
        tint: .teal
    )

    static let limit = Setting.feature("clipboard", "limit", default: 20)
    static let suggests = Setting.feature("clipboard", "suggests", default: true)

    private let model = ClipboardModel()

    public init() {}

    public func makeHomeWidget() -> AnyView? {
        AnyView(ClipboardPage(model: model))
    }

    public var pageHeight: CGFloat? {
        CardHeight.list(model.items.count, rowHeight: 32, spacing: 2, padding: 6) + (ClipboardPage.hasSearch(model.items.count) ? ClipboardPage.searchHeight : 0)
    }

    public var settingsTexts: [LocalizedStringResource] { ["Keep", "Suggest what to do with a copy", "History", "Clear History"] }

    public func makeSettingsView() -> AnyView? {
        AnyView(ClipboardSettings(model: model))
    }

    public func run(in context: IslandContext) async {
        let pasteboard = NSPasteboard.general
        var lastChange = pasteboard.changeCount
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(500))
            guard pasteboard.changeCount != lastChange else { continue }
            lastChange = pasteboard.changeCount
            if let item = model.record(pasteboard), let action = item.action, Self.suggests.value, !pasteboard.isFromNesos {
                context.present(.suggestion(action, model: model))
            } else {
                // It was about what was copied before.
                context.dismiss(IslandActivity.suggestionKey)
            }
        }
    }
}

/// A copied image: a small picture to show, and the original, compressed. A screenshot takes
/// about thirty megabytes once decoded.
struct ClipImage {
    let preview: NSImage
    private let original: Data
    private let isPacked: Bool

    init?(_ pasteboard: NSPasteboard) {
        if let png = pasteboard.data(forType: .png) {
            self.init(png)
        } else if let tiff = NSImage(pasteboard: pasteboard)?.tiffRepresentation {
            self.init(tiff)
        } else {
            return nil
        }
    }

    init?(_ data: Data) {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 160,
        ] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        preview = NSImage(cgImage: small, size: .zero)
        let packed = try? (data as NSData).compressed(using: .lz4) as Data
        isPacked = packed.map { $0.count < data.count } ?? false
        original = isPacked ? packed! : data
    }

    var full: NSImage? {
        guard isPacked else { return NSImage(data: original) }
        return (try? (original as NSData).decompressed(using: .lz4)).flatMap { NSImage(data: $0 as Data) }
    }
}

struct ClipItem: Identifiable {
    enum Content {
        case text(String)
        case image(ClipImage)
        case files([URL])
    }

    let id = UUID()
    let content: Content
    let action: ClipAction?
    let date = Date.now
    var isPinned: Bool

    init(content: Content, isPinned: Bool = false) {
        self.content = content
        self.isPinned = isPinned
        action = if case .text(let text) = content { ClipAction(text) } else { nil }
    }

    var text: String? {
        if case .text(let text) = content { text } else { nil }
    }

    /// Every word must be somewhere, in any order, whatever its case and accents.
    func matches(_ search: String) -> Bool {
        let words = search.split(whereSeparator: \.isWhitespace)
        let texts = switch content {
        case .text(let text): [text]
        case .image: [String(localized: "Image")]
        case .files(let urls): urls.map(\.lastPathComponent)
        }
        return words.allSatisfy { word in texts.contains { $0.localizedStandardContains(word) } }
    }
}

/// The part of a text to show for a search: a long one starts a little before the first word found.
nonisolated struct ClipExcerpt: Equatable {
    let text: String
    let found: [Range<String.Index>]

    init(_ whole: String, search: String) {
        let words = search.split(whereSeparator: \.isWhitespace)
        var line = whole.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
        if let first = words.compactMap({ line.localizedStandardRange(of: $0)?.lowerBound }).min(),
           line.distance(from: line.startIndex, to: first) > 30 {
            line = "…" + line[line.index(first, offsetBy: -12)...]
        }
        text = line
        found = words.compactMap { line.localizedStandardRange(of: $0) }
    }

    var attributed: AttributedString {
        var result = AttributedString(text)
        for range in found {
            guard let part = Range(range, in: result) else { continue }
            result[part].foregroundColor = .teal
        }
        return result
    }
}

@MainActor
@Observable
final class ClipboardModel {
    private(set) var items: [ClipItem] = []
    private(set) var justCopied: ClipItem.ID?
    @ObservationIgnored private var ownChange = -1

    private static let pinnedKey = "feature.clipboard.pinned"
    private static let ignoredTypes: Set<String> = [
        "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
        "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword",
    ]

    init() {
        let pinned = UserDefaults.standard.stringArray(forKey: Self.pinnedKey) ?? []
        items = pinned.map { ClipItem(content: .text($0), isPinned: true) }
    }

    /// The item that was copied, unless it is Nesos that copied, or a password.
    @discardableResult
    func record(_ pasteboard: NSPasteboard) -> ClipItem? {
        guard pasteboard.changeCount != ownChange else { return nil }
        let types = Set(pasteboard.types?.map(\.rawValue) ?? [])
        guard types.isDisjoint(with: Self.ignoredTypes) else { return nil }

        let content: ClipItem.Content
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            content = .files(urls)
        } else if let text = pasteboard.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let existing = items.firstIndex(where: { $0.text == text }) {
                let item = items.remove(at: existing)
                return insert(ClipItem(content: item.content, isPinned: item.isPinned))
            }
            content = .text(text)
        } else if let image = ClipImage(pasteboard) {
            content = .image(image)
        } else {
            return nil
        }
        return insert(ClipItem(content: content))
    }

    func copy(_ item: ClipItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        switch item.content {
        case .text(let text): pasteboard.setString(text, forType: .string)
        case .image(let image): pasteboard.writeObjects([image.full ?? image.preview])
        case .files(let urls): pasteboard.writeObjects(urls as [NSURL])
        }
        ownChange = pasteboard.changeCount
        justCopied = item.id
        IslandKeyboard.giveBack()
        Feedback.play(.tick)
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if justCopied == item.id { justCopied = nil }
        }
    }

    /// Copies a text made from an item, such as a colour written in another way.
    func copy(text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        ownChange = pasteboard.changeCount
        Feedback.play(.tick)
    }

    func togglePin(_ item: ClipItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].isPinned.toggle()
        savePins()
    }

    func remove(_ item: ClipItem) {
        items.removeAll { $0.id == item.id }
        savePins()
    }

    func clear() {
        items.removeAll { !$0.isPinned }
    }

    private func insert(_ item: ClipItem) -> ClipItem {
        items.insert(item, at: 0)
        let limit = ClipboardFeature.limit.value
        var unpinned = 0
        items = items.filter { item in
            guard !item.isPinned else { return true }
            unpinned += 1
            return unpinned <= limit
        }
        savePins()
        return item
    }

    private func savePins() {
        UserDefaults.standard.set(items.filter(\.isPinned).compactMap(\.text), forKey: Self.pinnedKey)
    }
}

private struct ClipboardPage: View {
    static let searchHeight: CGFloat = 36

    /// Below this, everything is in sight.
    static func hasSearch(_ count: Int) -> Bool { count > 3 }

    let model: ClipboardModel
    @State private var search = ""

    private var shown: [ClipItem] {
        let found = model.items.filter { $0.matches(search) }
        return found.filter(\.isPinned) + found.filter { !$0.isPinned }
    }

    var body: some View {
        if model.items.isEmpty {
            EmptyPage(systemImage: "doc.on.clipboard", text: "What you copy appears here")
        } else {
            let shown = shown
            VStack(spacing: 0) {
                if Self.hasSearch(model.items.count) || !search.isEmpty {
                    SearchLine(text: $search) { if let first = shown.first { model.copy(first) } }
                        .frame(height: Self.searchHeight, alignment: .bottom)
                }
                if shown.isEmpty {
                    Text("Nothing copied matches")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.ink(.quiet))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(shown) { item in
                                ClipRow(item: item, model: model, search: search)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .scrollIndicators(.never)
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
        }
    }
}

private struct SearchLine: View {
    @Binding var text: String
    let submit: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .bold)).foregroundStyle(.ink(.quiet))
            IslandTextField(String(localized: "Search"), text: $text) { _ in submit() }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(.ink(.quiet)).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Clear the search")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(.surface(.card), in: .rect(cornerRadius: Corner.row, style: .continuous))
    }
}

private struct ClipRow: View {
    let item: ClipItem
    let model: ClipboardModel
    let search: String
    @State private var isHovering = false

    var body: some View {
        Button { model.copy(item) } label: {
            HStack(spacing: 10) {
                preview
                Spacer(minLength: 8)
                if model.justCopied == item.id {
                    Label("Copied", systemImage: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.green)
                        .transition(.blurReplace)
                } else if isHovering || item.isPinned {
                    if isHovering, let action = item.action, let link = action.destination {
                        Button { NSWorkspace.shared.open(link) } label: {
                            Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .help(action.verb)
                    }
                    Button { model.togglePin(item) } label: {
                        Image(systemName: item.isPinned ? "pin.fill" : "pin")
                            .font(.system(size: 11))
                            .foregroundStyle(item.isPinned ? .yellow : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help(item.isPinned ? "Unpin" : "Pin")
                } else {
                    Text(item.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(.surface(.card).opacity(isHovering ? 1 : 0), in: .rect(cornerRadius: Corner.row))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.snappy(duration: 0.2), value: model.justCopied)
        .contextMenu {
            if let action = item.action {
                if let link = action.destination { Button(action.verb) { NSWorkspace.shared.open(link) } }
                if case .color(let color) = action { ColorCopies(color: color, model: model) { Button("Copy \($0)", action: $1) } }
                Divider()
            }
            Button(item.isPinned ? "Unpin" : "Pin") { model.togglePin(item) }
            Button("Delete", role: .destructive) { model.remove(item) }
            Divider()
            Button("Clear History") { model.clear() }
        }
    }

    @ViewBuilder
    private var preview: some View {
        switch item.content {
        case .text(let text):
            if case .color(let color) = item.action {
                Swatch(color: color).frame(width: 14, height: 14).frame(width: 16)
            } else {
                Image(systemName: item.action?.systemImage ?? "text.alignleft").font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 16)
            }
            Text(ClipExcerpt(text, search: search).attributed)
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.tail)
        case .image(let image):
            Image(nsImage: image.preview)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 34, height: 22)
                .clipShape(.rect(cornerRadius: Corner.thumbnail))
            Text("Image").font(.system(size: 12)).foregroundStyle(.secondary)
        case .files(let urls):
            Image(nsImage: NSWorkspace.shared.icon(forFile: urls[0].path))
                .resizable()
                .frame(width: 20, height: 20)
            Text(urls.count == 1 ? urls[0].lastPathComponent : String(localized: "\(urls.count) files"))
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

private struct ClipboardSettings: View {
    let model: ClipboardModel
    @AppStorage(ClipboardFeature.limit.key) private var limit = ClipboardFeature.limit.defaultValue
    @AppStorage(ClipboardFeature.suggests.key) private var suggests = ClipboardFeature.suggests.defaultValue

    var body: some View {
        Picker("Keep", selection: $limit) {
            Text("10 items").tag(10)
            Text("20 items").tag(20)
            Text("50 items").tag(50)
        }
        .findable("Keep")
        Toggle(isOn: $suggests) {
            Text("Suggest what to do with a copy")
            Text("Open a link, write to an address, find a place in Maps, or see a colour and copy it in another format.")
        }
        .findable("Suggest what to do with a copy")
        LabeledContent("History") {
            Button("Clear History") { model.clear() }
        }
        .findable("History")
        Text("Stays on this Mac, in memory: only pinned texts are saved. Passwords from password managers are skipped.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
