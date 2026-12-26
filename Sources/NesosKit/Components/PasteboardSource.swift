import AppKit

public extension NSPasteboard {
    private static let source = PasteboardType("org.nspasteboard.source")

    /// Says that Nesos made this copy, the way clipboard managers agreed on. To call after writing it.
    func signAsNesos() {
        if let id = Bundle.main.bundleIdentifier { setString(id, forType: Self.source) }
    }

    var isFromNesos: Bool { string(forType: Self.source).map { $0 == Bundle.main.bundleIdentifier } ?? false }
}
