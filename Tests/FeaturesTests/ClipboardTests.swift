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
}
