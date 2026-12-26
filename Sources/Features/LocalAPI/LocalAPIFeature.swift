import AppKit
import NesosAPI
import NesosKit
import os
import SwiftUI

public final class LocalAPIFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "localAPI",
        name: "Local API",
        systemImage: "terminal.fill",
        summary: "Lets your scripts show messages and progress in the island, with the nesos command.",
        category: .tools,
        tint: .indigo
    )

    private let model = LocalAPIModel()

    public init() {}

    public var settingsTexts: [LocalizedStringResource] { ["The nesos command"] }

    public func makeSettingsView() -> AnyView? {
        AnyView(LocalAPISettings(model: model))
    }

    public func run(in context: IslandContext) async {
        model.context = context
        let model = model
        do {
            let server = try APIServer { request in await model.respond(to: request) }
            defer { server.stop() }
            model.status = .listening
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                model.removeDeadProcesses()
            }
            model.clear()
            model.status = .off
        } catch {
            context.logger.error("Local API failed: \(String(describing: error), privacy: .public)")
            model.status = .failed(String(describing: error))
        }
    }
}

private struct LocalAPISettings: View {
    let model: LocalAPIModel

    @State private var link = CommandInstaller.installedLink()
    @State private var failure: String?

    var body: some View {
        LabeledContent("Status") {
            switch model.status {
            case .off: Text("Off")
            case .listening: Label("Listening", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .failed(let reason): Text(verbatim: reason).foregroundStyle(.red)
            }
        }
        LabeledContent {
            Button(link == nil ? "Install" : "Reinstall") {
                do {
                    link = try CommandInstaller.install()
                    failure = nil
                } catch {
                    failure = error.localizedDescription
                }
            }
        } label: {
            Text("The nesos command")
            if let failure {
                Text(verbatim: failure).foregroundStyle(.red)
            } else if let link {
                Text("Installed in \(link.deletingLastPathComponent().path)")
            } else {
                Text("Adds a link to it in a folder of your terminal's path.")
            }
        }
        .findable("The nesos command")
        LabeledContent("Try it") {
            Text(verbatim: "nesos notify \"Hello\" --icon hand.wave.fill")
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
        }
        Text("Only programs running under your account can use it. Nothing is open to the network.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
