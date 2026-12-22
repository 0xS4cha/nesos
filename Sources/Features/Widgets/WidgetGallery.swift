import CryptoKit
import Foundation
import NesosSystem

/// One widget of the community, as listed in the index of the gallery's repository.
nonisolated struct GalleryWidget: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let author: String
    let description: String
    let icon: String?
    let color: WidgetColor?
    let category: String
    let requires: [String]
    let file: String
    let sha256: String
    var translations: [String: Card]?
    /// The sites the script calls. Nil when its author did not say.
    var contacts: [String]?
    var options: [WidgetOption]?
    /// What the script prints, with invented data, by language.
    var examples: [String: WidgetContent]?

    struct Card: Codable, Equatable, Sendable {
        let name: String
        let description: String
    }

    /// The language Nesos is shown in, such as "fr".
    static var language: String {
        Bundle.main.preferredLocalizations.first.map { String($0.prefix(2)) } ?? "en"
    }

    func card(in language: String = Self.language) -> Card {
        translations?[language] ?? Card(name: name, description: description)
    }

    func example(in language: String = Self.language) -> WidgetContent? { examples?[language] ?? examples?["en"] }

    /// The file is written to disk under this name: nothing that could leave the folder.
    var isSafe: Bool {
        id.wholeMatch(of: /[a-z0-9][a-z0-9-]{0,40}/) != nil
            && file.wholeMatch(of: /[a-z0-9][a-z0-9-]{0,40}\.[a-z]{1,5}/) != nil
            && sha256.wholeMatch(of: /[0-9a-f]{64}/) != nil
    }

    static func title(ofCategory category: String) -> String {
        switch category {
        case "Everyday": String(localized: "Everyday")
        case "Developer": String(localized: "Developer")
        case "System": String(localized: "System")
        case "Home": String(localized: "Home")
        case "Media": String(localized: "Media")
        case "Other": String(localized: "Other")
        default: category
        }
    }

    var missingTools: [String] {
        requires.filter { tool in
            tool.wholeMatch(of: /[A-Za-z0-9._-]+/) == nil
                || !(CommandRunner.toolFolders + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).contains {
                    FileManager.default.isExecutableFile(atPath: "\($0)/\(tool)")
                }
        }
    }

    func matches(_ search: String) -> Bool {
        let card = card()
        return search.isEmpty || [name, description, card.name, card.description, author, category].contains { $0.localizedStandardContains(search) }
    }
}

nonisolated extension GalleryWidget {
    private enum Key: String, CodingKey {
        case id, name, author, description, icon, color, category, requires, file, sha256, translations, contacts, options, examples
    }

    private struct Lossy<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: any Decoder) { value = try? Value(from: decoder) }
    }

    /// An option or an example this version cannot read is left out, not the widget.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        self.init(
            id: try values.decode(String.self, forKey: .id),
            name: try values.decode(String.self, forKey: .name),
            author: try values.decode(String.self, forKey: .author),
            description: try values.decode(String.self, forKey: .description),
            icon: try values.decodeIfPresent(String.self, forKey: .icon),
            color: try values.decodeIfPresent(WidgetColor.self, forKey: .color),
            category: try values.decode(String.self, forKey: .category),
            requires: try values.decode([String].self, forKey: .requires),
            file: try values.decode(String.self, forKey: .file),
            sha256: try values.decode(String.self, forKey: .sha256),
            translations: try values.decodeIfPresent([String: Card].self, forKey: .translations),
            contacts: try? values.decodeIfPresent([String].self, forKey: .contacts),
            options: (try? values.decodeIfPresent([Lossy<WidgetOption>].self, forKey: .options))?.compactMap(\.value).filter(\.isSafe),
            examples: (try? values.decodeIfPresent([String: Lossy<WidgetContent>].self, forKey: .examples))?.compactMapValues(\.value)
        )
    }

    /// Kept with an installed widget: everything but the examples.
    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: Key.self)
        try values.encode(id, forKey: .id)
        try values.encode(name, forKey: .name)
        try values.encode(author, forKey: .author)
        try values.encode(description, forKey: .description)
        try values.encodeIfPresent(icon, forKey: .icon)
        try values.encodeIfPresent(color, forKey: .color)
        try values.encode(category, forKey: .category)
        try values.encode(requires, forKey: .requires)
        try values.encode(file, forKey: .file)
        try values.encode(sha256, forKey: .sha256)
        try values.encodeIfPresent(translations, forKey: .translations)
        try values.encodeIfPresent(contacts, forKey: .contacts)
        try values.encodeIfPresent(options, forKey: .options)
    }
}

nonisolated enum GalleryFailure: Error, Equatable {
    case unavailable
    case changed
    case nameTaken(String)

    var message: String {
        switch self {
        case .unavailable: String(localized: "Could not reach the gallery.")
        case .changed: String(localized: "The script is not the one that was reviewed. Try again in a few minutes.")
        case .nameTaken(let file): String(localized: "You already have a script named \(file).")
        }
    }
}

nonisolated struct WidgetGallery: Sendable {
    static let page = URL(string: "https://github.com/0xS4cha/nesos-widgets")!

    var base = ProcessInfo.processInfo.environment["NESOS_GALLERY"].flatMap(URL.init(string:))
        ?? URL(string: "https://raw.githubusercontent.com/0xS4cha/nesos-widgets/main")!

    func list() async throws(GalleryFailure) -> [GalleryWidget] {
        let data = try await fetch("index.json", limit: 1 << 20)
        guard let widgets = Self.read(data) else { throw .unavailable }
        return widgets
    }

    /// An entry this version cannot read is left out, not the whole list.
    static func read(_ data: Data) -> [GalleryWidget]? {
        struct Index: Decodable { let widgets: [Entry] }
        struct Entry: Decodable {
            let widget: GalleryWidget?
            init(from decoder: any Decoder) { widget = try? GalleryWidget(from: decoder) }
        }
        return try? JSONDecoder().decode(Index.self, from: data).widgets.compactMap(\.widget).filter(\.isSafe)
    }

    /// The code of a widget, exactly as reviewed.
    func script(of widget: GalleryWidget) async throws(GalleryFailure) -> Data {
        guard widget.isSafe else { throw .changed }
        let data = try await fetch("widgets/\(widget.id)/\(widget.file)", limit: 64 * 1024)
        guard Self.hash(data) == widget.sha256, String(data: data, encoding: .utf8) != nil else { throw .changed }
        return data
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func fetch(_ path: String, limit: Int) async throws(GalleryFailure) -> Data {
        var request = URLRequest(url: base.appending(path: path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("Nesos", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200, data.count <= limit else { throw GalleryFailure.unavailable }
            return data
        } catch {
            throw .unavailable
        }
    }
}

/// The lines two versions of a script do not share.
nonisolated struct ScriptChange: Identifiable, Equatable, Sendable {
    enum Kind: Sendable { case same, added, removed }

    let id: Int
    let kind: Kind
    let text: String

    static func between(_ old: String?, _ new: String) -> [ScriptChange] {
        let after = new.components(separatedBy: "\n")
        guard let before = old?.components(separatedBy: "\n") else {
            return after.enumerated().map { ScriptChange(id: $0, kind: .same, text: $1) }
        }
        var removed = Set<Int>(), added = Set<Int>()
        for change in after.difference(from: before) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): added.insert(offset)
            }
        }
        var result: [ScriptChange] = []
        func add(_ kind: Kind, _ text: String) { result.append(ScriptChange(id: result.count, kind: kind, text: text)) }
        var i = 0, j = 0
        while i < before.count || j < after.count {
            if i < before.count, removed.contains(i) {
                add(.removed, before[i])
                i += 1
            } else if j < after.count, added.contains(j) {
                add(.added, after[j])
                j += 1
            } else {
                add(.same, after[j])
                i += 1
                j += 1
            }
        }
        return result
    }
}
