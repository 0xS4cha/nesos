import AppKit
import Carbon.HIToolbox
import NesosKit
import NesosSystem
import SwiftUI

struct ShortcutsView: View {
    let center: ShortcutCenter

    @State private var recording: String?

    var body: some View {
        Form {
            Section {
                ForEach(center.builtIn) { row($0) }
            } header: {
                Text("Island")
            } footer: {
                Text("Once open this way, the arrow keys change page and Escape closes the island. It closes by itself after 10 seconds.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section("Features") {
                ForEach(center.fromFeatures) { row($0) }
            }
            Section {
                HStack {
                    Spacer()
                    Button("Remove All") { center.removeAll() }.disabled(center.combos.isEmpty)
                    Button("Use Suggested") { center.useSuggested() }
                }
            }
        }
        .formStyle(.grouped)
        .onDisappear { stop() }
    }

    private func row(_ command: FeatureCommand) -> some View {
        LabeledContent {
            HStack(spacing: 6) {
                if let combo = center.combos[command.id], recording != command.id {
                    Button { center.set(nil, for: command.id) } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .foregroundStyle(.tertiary)
                        .help("Remove")
                    recordButton(command.id, title: Text(verbatim: combo.label))
                } else {
                    recordButton(command.id, title: recording == command.id ? Text("Type it…") : Text("Record"))
                }
            }
        } label: {
            Label { Text(verbatim: command.title) } icon: { Image(systemName: command.systemImage) }
            if center.refused.contains(command.id) {
                Text("Another app already uses it.").foregroundStyle(.red)
            } else if center.combos[command.id] != nil, !center.isOn(command.id) {
                Text("Its feature is off.")
            }
        }
        .findable(name: command.title)
    }

    private func recordButton(_ id: String, title: Text) -> some View {
        Button { recording == id ? stop() : record(id) } label: { title.frame(minWidth: 70) }
            .background { if recording == id { KeyCatcher { caught($0, for: id) } } }
    }

    private func record(_ id: String) {
        center.pause()
        recording = id
    }

    private func stop() {
        guard recording != nil else { return }
        recording = nil
        center.start()
    }

    private func caught(_ combo: KeyCombo, for id: String) {
        if combo == KeyCombo(code: kVK_Escape) { return stop() }
        guard combo.isSafe else { return NSSound.beep() }
        recording = nil
        center.set(combo, for: id)
    }
}

/// Catches the next key press of the window while it is on screen.
private struct KeyCatcher: NSViewRepresentable {
    let caught: (KeyCombo) -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ view: CatcherView, context: Context) { view.caught = caught }

    final class CatcherView: NSView {
        var caught: (KeyCombo) -> Void = { _ in }
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = window == nil ? nil : NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, event.window == self.window else { return event }
                self.caught(KeyCombo(code: Int(event.keyCode), modifiers: event.modifierFlags))
                return nil
            }
        }
    }
}
