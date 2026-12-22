@preconcurrency import AVFoundation
import NesosKit
import SwiftUI

/// The camera, on only between `start` and `stop`. Nothing is recorded.
nonisolated final class MirrorCamera: Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "app.nesos.mirror")

    /// Starting takes a moment, so it stays off the main thread. False without a usable camera.
    func start(_ id: String?) async -> Bool {
        await withCheckedContinuation { done in
            queue.async { [session] in
                let device = id.flatMap { AVCaptureDevice(uniqueID: $0) } ?? AVCaptureDevice.default(for: .video)
                guard let device, let input = try? AVCaptureDeviceInput(device: device) else { return done.resume(returning: false) }
                session.beginConfiguration()
                session.inputs.forEach(session.removeInput)
                let fits = session.canAddInput(input)
                if fits { session.addInput(input) }
                session.sessionPreset = .high
                session.commitConfiguration()
                if fits { session.startRunning() }
                done.resume(returning: fits && session.isRunning)
            }
        }
    }

    func stop() {
        queue.async { [session] in
            session.stopRunning()
            session.inputs.forEach(session.removeInput)
        }
    }

    static var devices: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera], mediaType: .video, position: .unspecified
        ).devices
    }
}

struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    let isMirrored: Bool

    func makeNSView(context: Context) -> PreviewView { PreviewView(session: session) }
    func updateNSView(_ view: PreviewView, context: Context) { view.isMirrored = isMirrored }

    final class PreviewView: NSView {
        private let preview: AVCaptureVideoPreviewLayer
        var isMirrored = true { didSet { mirror() } }

        init(session: AVCaptureSession) {
            preview = AVCaptureVideoPreviewLayer(session: session)
            super.init(frame: .zero)
            preview.videoGravity = .resizeAspectFill
            layer = preview
            wantsLayer = true
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func layout() {
            super.layout()
            mirror()
        }

        private func mirror() {
            guard let connection = preview.connection, connection.isVideoMirroringSupported else { return }
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = isMirrored
        }
    }
}
