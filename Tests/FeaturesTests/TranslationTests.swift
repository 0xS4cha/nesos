import Foundation
import Testing

struct TranslationTests {
    private struct Catalog: Decodable {
        struct Entry: Decodable { let localizations: [String: Localization]? }
        struct Localization: Decodable { let stringUnit: Unit }
        struct Unit: Decodable { let value: String }
        let strings: [String: Entry]
    }

    private static let app = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/NesosApp").standardized

    private static func languages() throws -> [String] {
        let info = try PropertyListSerialization.propertyList(from: Data(contentsOf: app.appending(path: "Info.plist")), format: nil) as? [String: Any]
        return try #require(info?["CFBundleLocalizations"] as? [String]).filter { $0 != "en" }
    }

    /// The values a text shows, in the order the code gives them: "2lld" is the second one, a number.
    private static func values(in text: String) -> [String] {
        var place = 0
        return text.matches(of: /%(?:(\d+)\$)?(lld|@|%)/).compactMap { match in
            guard match.2 != "%" else { return nil }
            place += 1
            return (match.1.map(String.init) ?? "\(place)") + match.2
        }.sorted()
    }

    @Test(arguments: ["Localizable", "InfoPlist"])
    func everyTextIsInEveryLanguage(name: String) throws {
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: Self.app.appending(path: "Resources/\(name).xcstrings")))
        let languages = try Self.languages()
        #expect(languages.count >= 5)
        for (key, entry) in catalog.strings {
            // Without a letter of its own, such as "%lld%%", a text is the same everywhere.
            guard key.replacing(/%(?:\d+\$)?(?:lld|@|%)/, with: "").contains(where: \.isLetter), key != "%lld ms" else { continue }
            for language in languages {
                let text = entry.localizations?[language]?.stringUnit.value
                #expect(text?.isEmpty == false, "\(language) lacks: \(key)")
                if let text, name == "Localizable" { #expect(Self.values(in: text) == Self.values(in: key), "\(language) shows other values: \(key)") }
            }
        }
    }
}
