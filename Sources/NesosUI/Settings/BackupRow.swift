import AppKit
import NesosKit
import SwiftUI
import UniformTypeIdentifiers

struct BackupRow: View {
    let files: SettingsFiles

    var body: some View {
        LabeledContent {
            HStack {
                Button("Export…", action: files.exportAll)
                Button("Import…", action: files.open)
            }
            .fixedSize()
        } label: {
            Text("Back up the settings")
            Text("A file for another Mac: your choices, profiles, shortcuts and the options of your widgets. Secret keys, pinned texts, the shelf and the teleprompter's text stay here.")
        }
        .findable("Back up the settings")
    }
}

/// Writes and reads the files of settings, and says what happens.
struct SettingsFiles {
    let host: FeatureHost
    let profiles: ProfileStore

    func exportAll() {
        save(SettingsBackup(of: host, profiles: profiles), as: String(localized: "Nesos Settings"))
    }

    func export(_ profile: Profile) {
        save(SettingsBackup(sharing: profiles.current.first { $0.id == profile.id } ?? profile), as: "Nesos – \(profile.name)")
    }

    private func save(_ backup: SettingsBackup, as name: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try backup.data().write(to: url, options: .atomic)
        } catch {
            say(String(localized: "The file could not be saved."), error.localizedDescription)
        }
    }

    func open() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let backup = try SettingsBackup(reading: Data(contentsOf: url))
            if backup.isOneProfile {
                let added = profiles.add(backup.profiles[0])
                say(String(localized: "Profile added: \(added.name)"), String(localized: "Turn it on in Settings › Profiles."))
            } else if confirms() {
                try replace(with: backup)
            }
        } catch SettingsBackup.Failure.tooRecent {
            say(String(localized: "This file comes from a newer Nesos."), String(localized: "Update Nesos, then import it again."))
        } catch SettingsBackup.Failure.notNesos {
            say(String(localized: "This is not a file of Nesos settings."), "")
        } catch {
            say(String(localized: "The settings could not be imported."), error.localizedDescription)
        }
    }

    private static let previous = URL.applicationSupportDirectory.appending(path: "Nesos/Before the last import.json")

    private func confirms() -> Bool {
        let alert = NSAlert()
        alert.messageText = String(localized: "Replace all your settings?")
        alert.informativeText = String(localized: "Nesos reopens with those of the file, and downloads its widgets from the gallery. The settings you have now are kept in Library/Application Support/Nesos, in a file you can import.")
        alert.addButton(withTitle: String(localized: "Replace and Reopen"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func replace(with backup: SettingsBackup) throws {
        try FileManager.default.createDirectory(at: Self.previous.deletingLastPathComponent(), withIntermediateDirectories: true)
        try SettingsBackup(of: host, profiles: profiles).data().write(to: Self.previous, options: .atomic)
        try backup.replaceAll()
        reopen()
    }

    /// Opens the app again once this one is gone.
    private func reopen() {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; exec open \"$2\"", "sh", "\(getpid())", Bundle.main.bundlePath]
        try? process.run()
        NSApplication.shared.terminate(nil)
    }

    private func say(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}
