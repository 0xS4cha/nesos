import AppKit
@testable import FeatureClipboard
import NesosKit
import Testing

@MainActor
struct ClipboardTests {
    let pasteboard = NSPasteboard(name: .init("nesos.tests.\(UUID().uuidString)"))

    private func copy(_ text: String, extraType: String? = nil) {
        pasteboard.clearContents()
        var types: [NSPasteboard.PasteboardType] = [.string]
        if let extraType { types.append(.init(extraType)) }
        pasteboard.declareTypes(types, owner: nil)
        pasteboard.setString(text, forType: .string)
        if let extraType { pasteboard.setString("", forType: .init(extraType)) }
    }

    @Test func recordsNewestFirstAndMovesDuplicatesUp() {
        let model = ClipboardModel()
        let pinned = model.items.count
        copy("one"); model.record(pasteboard)
        copy("two"); model.record(pasteboard)
        copy("one"); model.record(pasteboard)
        #expect(model.items.prefix(2).map(\.text) == ["one", "two"])
        #expect(model.items.count == pinned + 2)
    }

    @Test func imagesComeBackWhole() throws {
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: 600, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        for (type, format) in [(NSPasteboard.PasteboardType.png, NSBitmapImageRep.FileType.png), (.tiff, .tiff)] {
            pasteboard.clearContents()
            pasteboard.setData(bitmap.representation(using: format, properties: [:]), forType: type)
            let image = try #require(ClipImage(pasteboard))
            #expect(image.preview.cgImage(forProposedRect: nil, context: nil, hints: nil)?.width == 160)
            #expect(image.full?.representations.first?.pixelsWide == 900)
        }
    }

    @Test func skipsPasswords() {
        let model = ClipboardModel()
        let before = model.items.count
        copy("hunter2", extraType: "org.nspasteboard.ConcealedType")
        model.record(pasteboard)
        #expect(model.items.count == before)
    }

    @Test func keepsOnlyTheLimit() {
        let model = ClipboardModel()
        for index in 0..<(ClipboardFeature.limit.value + 5) {
            copy("item \(index)")
            model.record(pasteboard)
        }
        #expect(model.items.filter { !$0.isPinned }.count == ClipboardFeature.limit.value)
    }

    @Test func aCopyThatIsOneThingHasItsAction() throws {
        #expect(ClipAction(" https://www.nesos.dev/a?token=1\n")?.label == "nesos.dev", "nothing after the site")
        #expect(ClipAction("www.apple.com")?.destination == URL(string: "https://www.apple.com"))
        #expect(ClipAction("zoe@example.com") == .mail("zoe@example.com"))
        #expect(ClipAction("zoe@example.com")?.destination?.absoluteString == "mailto:zoe@example.com")
        let place = try #require(ClipAction("1 Infinite Loop, Cupertino, CA 95014"))
        #expect(place.destination?.absoluteString.hasPrefix("maps://?q=1%20Infinite") == true)
        for text in ["main.rs", "see https://apple.com", "file:///etc/hosts", "javascript:alert(1)", "ssh://a.b", "12", "", "#12", "#include", "https://"] {
            #expect(ClipAction(text) == nil, "\(text)")
        }
    }

    @Test func coloursAreReadAndWrittenInEachFormat() throws {
        let color = try #require(ClipColor("#7c5cff"))
        #expect(color.text(as: .hex) == "#7C5CFF" && color.text(as: .rgb) == "rgb(124, 92, 255)" && color.text(as: .hsl) == "hsl(252, 100%, 68%)")
        #expect(ClipColor("rgb(124, 92, 255)")?.hex == "#7C5CFF" && ClipColor("rgba(124 92 255 / 50%)")?.hex == "#7C5CFF")
        #expect(ClipColor("hsl(120, 100%, 25%)")?.hex == "#008000")
        #expect(ClipColor("#fff")?.text(as: .hsl) == "hsl(0, 0%, 100%)")
        for text in ["rgb(300, 0, 0)", "hsl(20, 200%, 1%)", "7c5cff", "#ggg", "rgb(1,2)"] { #expect(ClipColor(text) == nil, "\(text)") }
    }

    @Test func onlyWhatOthersCopyIsSuggested() throws {
        let model = ClipboardModel()
        copy("https://apple.com")
        #expect(try #require(model.record(pasteboard)).action != nil)
        copy("https://apple.com", extraType: "org.nspasteboard.ConcealedType")
        #expect(model.record(pasteboard) == nil)
    }

    @Test func searchForgivesCaseAccentsAndOrder() {
        let address = ClipItem(content: .text("12 rue des Lilas\n69003 Lyon, chez Zoé"))
        for search in ["", "lyon", "ZOE", "lyon rue", "  lilas "] { #expect(address.matches(search)) }
        #expect(!address.matches("lyon paris"))
        let file = ClipItem(content: .files([URL(filePath: "/tmp/secret/Devis.pdf")]))
        #expect(file.matches("devis") && !file.matches("secret"))
    }

    @Test func anExcerptShowsWhatWasFound() {
        #expect(ClipExcerpt("  short\ntext ", search: "").text == "short text")
        let far = ClipExcerpt(String(repeating: "word ", count: 40) + "the invoice is here", search: "invoice")
        #expect(far.text.hasPrefix("…"))
        #expect(far.found.map { String(far.text[$0]) } == ["invoice"])
        #expect(far.text.distance(from: far.text.startIndex, to: far.found[0].lowerBound) < 15)
    }
}
