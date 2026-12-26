import AVFoundation
import NesosKit
import SwiftUI

public final class MirrorFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "mirror",
        name: "Mirror",
        systemImage: "person.crop.rectangle",
        summary: "See yourself under the camera before a call. The camera is only on while you look.",
        category: .communication,
        tint: .green
    )

    static let camera = Setting.feature("mirror", "camera", default: "")
    static let flips = Setting.feature("mirror", "flips", default: true)

    private let model = MirrorModel()

    public init() {}

    public func run(in context: IslandContext) async {
        model.context = context
        await untilCancelled()
        model.close()
    }

    public func makeHomeWidget() -> AnyView? { AnyView(MirrorPage(model: model)) }
    public var settingsTexts: [LocalizedStringResource] { ["Flip the picture, as in a mirror"] }

    public func makeSettingsView() -> AnyView? { AnyView(MirrorSettings()) }

    public var commands: [FeatureCommand] {
        [FeatureCommand(id: "mirror.toggle", title: String(localized: "Open or close the mirror"), systemImage: "person.crop.rectangle") { [model] in
            model.isOpen ? model.close() : model.open()
        }]
    }

    public var permissions: [Permission] {
        [Permission(
            id: "camera",
            title: "Camera",
            reason: "To show you in the mirror. The picture stays on your Mac and is not recorded.",
            systemImage: "camera.fill",
            isGranted: { AVCaptureDevice.authorizationStatus(for: .video) == .authorized },
            request: {
                if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                    Task { _ = await AVCaptureDevice.requestAccess(for: .video) }
                } else {
                    Permission.openPrivacySettings("Privacy_Camera")
                }
            }
        )]
    }
}

@Observable
final class MirrorModel {
    enum State { case off, starting, on, denied, unavailable }

    private(set) var state = State.off
    @ObservationIgnored var context: IslandContext?
    /// Nothing of the camera is loaded before the first look.
    @ObservationIgnored private(set) lazy var camera = MirrorCamera()
    @ObservationIgnored private let mayLook: () async -> Bool
    @ObservationIgnored private let turnOn: (() async -> Bool)?
    @ObservationIgnored private let turnOff: (() -> Void)?
    @ObservationIgnored private var starting: Task<Void, Never>?

    init(
        mayLook: @escaping () async -> Bool = { await AVCaptureDevice.requestAccess(for: .video) },
        turnOn: (() async -> Bool)? = nil,
        turnOff: (() -> Void)? = nil
    ) {
        self.mayLook = mayLook
        self.turnOn = turnOn
        self.turnOff = turnOff
    }

    var isOpen: Bool { state != .off }

    func open() {
        guard !isOpen, !ScreenLock.isLocked, context?.isConcealed != true else { return }
        state = .starting
        context?.present(.mirror(self))
        context?.expand(on: "mirror")
        starting = Task { [weak self, mayLook, turnOn] in
            guard await mayLook() else {
                if !Task.isCancelled { self?.state = .denied }
                return
            }
            guard !Task.isCancelled else { return }
            guard let self else { return }
            let choice = MirrorFeature.camera.value
            let isOn = if let turnOn { await turnOn() } else { await camera.start(choice.isEmpty ? nil : choice) }
            // Closed meanwhile: `close` came before the camera was on.
            guard !Task.isCancelled else { return self.shut() }
            self.state = isOn ? .on : .unavailable
        }
    }

    /// Also called when the view leaves: the camera never stays on behind a closed island.
    func close() {
        guard isOpen else { return }
        starting?.cancel()
        shut()
        state = .off
        context?.dismiss("mirror")
    }

    private func shut() {
        if let turnOff { turnOff() } else { camera.stop() }
    }
}

private extension IslandActivity {
    static func mirror(_ model: MirrorModel) -> Self {
        IslandActivity(key: "mirror", priority: .high, accent: .green) {
            Image(systemName: "person.crop.rectangle").foregroundStyle(.green)
        } trailing: {
            EmptyView()
        } expanded: {
            MirrorView(model: model).onDisappear { model.close() }
        }
        .hiddenOnLockScreen()
    }
}

private struct MirrorView: View {
    let model: MirrorModel

    @AppStorage(MirrorFeature.flips.key) private var flips = MirrorFeature.flips.defaultValue

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Corner.panel, style: .continuous).fill(.surface(.card))
            switch model.state {
            case .on:
                CameraPreview(session: model.camera.session, isMirrored: flips)
                    .clipShape(.rect(cornerRadius: Corner.panel, style: .continuous))
                    .transition(.opacity)
            case .denied:
                VStack(spacing: 10) {
                    Text("Nesos may not use the camera").font(.system(size: 13, weight: .semibold))
                    AnswerButton("Open System Settings", isReady: true) { Permission.openPrivacySettings("Privacy_Camera") }.frame(width: 200)
                }
            case .unavailable:
                Text("No camera found").font(.system(size: 13, weight: .semibold))
            case .off, .starting:
                ProgressView().controlSize(.small)
            }
        }
        .animation(.easeOut(duration: 0.25), value: model.state)
        .frame(maxWidth: 290, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) {
            VStack(spacing: 8) {
                RoundButton(systemImage: "xmark", help: "Close") { model.close() }
                RoundButton(systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right", help: "Flip the picture") { flips.toggle() }
            }
        }
    }
}

private struct MirrorPage: View {
    let model: MirrorModel

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.crop.rectangle").font(.system(size: 34, weight: .light)).foregroundStyle(.green)
            Text("Check your light and your hair before a call.").font(.system(size: 13)).foregroundStyle(.ink(.soft))
            AnswerButton("Open the Mirror", isProminent: true, isReady: true) { model.open() }.frame(width: 180)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct MirrorSettings: View {
    @AppStorage(MirrorFeature.camera.key) private var camera = MirrorFeature.camera.defaultValue
    @AppStorage(MirrorFeature.flips.key) private var flips = MirrorFeature.flips.defaultValue
    @State private var devices: [(id: String, name: String)] = []

    var body: some View {
        Picker("Camera", selection: $camera) {
            Text("Automatic").tag("")
            ForEach(devices, id: \.id) { Text(verbatim: $0.name).tag($0.id) }
            if !camera.isEmpty, !devices.contains(where: { $0.id == camera }) { Text("Not connected").tag(camera) }
        }
        .onAppear { devices = MirrorCamera.devices.map { ($0.uniqueID, $0.localizedName) } }
        Toggle("Flip the picture, as in a mirror", isOn: $flips).findable("Flip the picture, as in a mirror")
        Text("The camera turns on when you open the mirror, and off as soon as the island closes. Nothing is recorded.")
            .font(.caption).foregroundStyle(.secondary)
    }
}
