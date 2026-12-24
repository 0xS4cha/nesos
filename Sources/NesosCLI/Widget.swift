import Darwin
import Foundation
import NesosAPI

func createWidget(_ name: String, in folder: String?) throws {
    let script = try WidgetWorkshop.create(name, in: folder.map { URL(filePath: $0) })
    print("Created \(script.path)")
    if let folder {
        print("Fill in widget.json and example.json next to it, then try: nesos widget check \(folder)/\(name)")
    } else {
        print("Edit it, try it with: nesos widget check \(name)")
        print("Then turn it on in Nesos: Settings › Widgets › Installed.")
    }
}

/// Exits with 0 when Nesos would show the widget, warnings included.
func checkWidget(_ word: String, _ arguments: [String]) throws -> Int32 {
    let script = try WidgetWorkshop.script(named: word)
    let output = try WidgetWorkshop.run(script, arguments)
    let complaints = output.errors.split(separator: "\n").suffix(5).map { "  \($0)" }.joined(separator: "\n")
    guard output.status == 0 else {
        complain("\(script.lastPathComponent) ended with status \(output.status)\(complaints.isEmpty ? "." : ":\n\(complaints)")")
        return 1
    }
    let contacts = WidgetWorkshop.contacts(of: script)
    var isFine = report(WidgetCheck(output.data), of: script.lastPathComponent, contacts: contacts, note: " in \(output.seconds.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en")))) s")
    if !complaints.isEmpty { print("It also wrote to its error output, which Nesos only shows when a script fails:\n\(complaints)") }

    // The previews of a widget for the gallery.
    let folder = script.deletingLastPathComponent()
    if FileManager.default.fileExists(atPath: folder.appending(path: "widget.json").path) {
        for name in ["example.json", "example.es.json", "example.fr.json"] {
            guard let data = try? Data(contentsOf: folder.appending(path: name)) else { continue }
            isFine = report(WidgetCheck(data), of: name, contacts: contacts) && isFine
        }
    }
    return isFine ? 0 : 1
}

private func report(_ found: WidgetCheck, of name: String, contacts: Set<String>?, note: String = "") -> Bool {
    var check = found
    for icon in check.icons where SymbolNames.exists(icon.name) == false { check.warn(icon.path, "no SF Symbol is named \(icon.name)") }
    if let contacts {
        for image in check.images where !contacts.contains(image.host) {
            check.warn(image.path, "does not show: add \(image.host) to the contacts of widget.json")
        }
    }
    if check.errors.isEmpty {
        print("✓ \(name): Nesos can show it\(note)" + (check.keys.isEmpty ? ", but it says nothing" : " (\(check.keys.joined(separator: ", ")))"))
    } else {
        print("✗ \(name): to fix")
        check.errors.forEach { print("  error: \($0)") }
    }
    check.warnings.forEach { print("  warning: \($0)") }
    return check.errors.isEmpty
}

/// AppKit knows the symbols. It is only loaded here: the hooks of coding agents run this program all the time, and must stay quick.
private enum SymbolNames {
    private static let image: NSObject.Type? = {
        dlopen("/System/Library/Frameworks/AppKit.framework/AppKit", RTLD_LAZY)
        return NSClassFromString("NSImage") as? NSObject.Type
    }()

    /// Nil when AppKit did not answer.
    static func exists(_ name: String) -> Bool? {
        let selector = NSSelectorFromString("imageWithSystemSymbolName:accessibilityDescription:")
        guard let image, image.responds(to: selector) else { return nil }
        return image.perform(selector, with: name, with: nil) != nil
    }
}
