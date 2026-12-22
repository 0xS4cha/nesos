import AudioToolbox
import CoreAudio
import Dispatch

nonisolated public struct VolumeLevel: Equatable, Sendable {
    public var value: Double
    public var isMuted: Bool
}

nonisolated public struct AudioOutput: Identifiable, Equatable, Sendable {
    public let id: AudioObjectID
    public let name: String
    public let systemImage: String
}

nonisolated public enum SystemVolume {
    public static func updates() -> AsyncStream<VolumeLevel> {
        AsyncStream { continuation in
            let observer = VolumeObserver(continuation: continuation)
            observer.start()
            continuation.onTermination = { _ in observer.stop() }
        }
    }

    public static func level() -> VolumeLevel? {
        guard let device = defaultDevice() else { return nil }
        var volume = Float32(0)
        guard get(device, VolumeObserver.volumeAddress, into: &volume) else { return nil }
        var muted = UInt32(0)
        _ = get(device, VolumeObserver.muteAddress, into: &muted)
        return VolumeLevel(value: Double(volume), isMuted: muted != 0)
    }

    public static func set(_ value: Double) {
        guard let device = defaultDevice() else { return }
        var volume = Float32(min(max(value, 0), 1))
        set(device, VolumeObserver.volumeAddress, to: &volume)
        if value > 0 { setMuted(false) }
    }

    public static func setMuted(_ muted: Bool) {
        guard let device = defaultDevice() else { return }
        var flag = UInt32(muted ? 1 : 0)
        set(device, VolumeObserver.muteAddress, to: &flag)
    }

    /// Where macOS can play sound.
    public static func outputs() -> [AudioOutput] {
        CaptureDevices.objects(kAudioHardwarePropertyDevices).compactMap { device in
            var canBeDefault = CaptureDevices.address(kAudioDevicePropertyDeviceCanBeDefaultDevice, scope: kAudioDevicePropertyScopeOutput)
            var flag = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
            let transport = CaptureDevices.value(kAudioDevicePropertyTransportType, of: device, default: UInt32(0))
            guard AudioObjectGetPropertyData(device, &canBeDefault, 0, nil, &size, &flag) == noErr, flag != 0,
                  // Those that Nesos makes to change the volume of one app are among them.
                  transport != kAudioDeviceTransportTypeAggregate,
                  let name = CaptureDevices.string(kAudioObjectPropertyName, of: device) else { return nil }
            return AudioOutput(id: device, name: name, systemImage: symbol(for: transport))
        }
    }

    public static var currentOutput: AudioObjectID? { defaultDevice() }

    public static func select(_ output: AudioOutput) {
        var id = output.id
        set(AudioObjectID(kAudioObjectSystemObject), VolumeObserver.defaultDeviceAddress, to: &id)
    }

    private static func symbol(for transport: UInt32) -> String {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: "laptopcomputer"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: "headphones"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: "display"
        case kAudioDeviceTransportTypeAirPlay: "airplayaudio"
        default: "hifispeaker.fill"
        }
    }

    static func defaultDevice() -> AudioObjectID? {
        var id = AudioObjectID(kAudioObjectUnknown)
        guard get(AudioObjectID(kAudioObjectSystemObject), VolumeObserver.defaultDeviceAddress, into: &id),
              id != kAudioObjectUnknown else { return nil }
        return id
    }

    private static func get<T: BitwiseCopyable>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, into value: inout T) -> Bool {
        var address = address
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr
    }

    private static func set<T: BitwiseCopyable>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, to value: inout T) {
        var address = address
        guard AudioObjectHasProperty(object, &address) else { return }
        AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }
}

nonisolated final class VolumeObserver: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.nesos.volume")
    private let continuation: AsyncStream<VolumeLevel>.Continuation
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var deviceChanged: AudioObjectPropertyListenerBlock = { _, _ in }
    private var levelChanged: AudioObjectPropertyListenerBlock = { _, _ in }

    static let defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    static let volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )
    static let muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )

    init(continuation: AsyncStream<VolumeLevel>.Continuation) {
        self.continuation = continuation
        deviceChanged = { [weak self] _, _ in self?.bindDefaultDevice() }
        levelChanged = { [weak self] _, _ in self?.emit() }
    }

    func start() {
        queue.async { [self] in
            var address = Self.defaultDeviceAddress
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, deviceChanged)
            bindDefaultDevice()
        }
    }

    func stop() {
        queue.async { [self] in
            var address = Self.defaultDeviceAddress
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, deviceChanged)
            unbindDevice()
        }
    }

    private func bindDefaultDevice() {
        unbindDevice()
        var address = Self.defaultDeviceAddress
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr else { return }
        device = id
        for var property in [Self.volumeAddress, Self.muteAddress] where AudioObjectHasProperty(id, &property) {
            AudioObjectAddPropertyListenerBlock(id, &property, queue, levelChanged)
        }
        emit()
    }

    private func unbindDevice() {
        guard device != kAudioObjectUnknown else { return }
        for var property in [Self.volumeAddress, Self.muteAddress] {
            AudioObjectRemovePropertyListenerBlock(device, &property, queue, levelChanged)
        }
        device = AudioObjectID(kAudioObjectUnknown)
    }

    private func emit() {
        var volume = Float32(0)
        var volumeSize = UInt32(MemoryLayout<Float32>.size)
        var volumeAddress = Self.volumeAddress
        guard AudioObjectGetPropertyData(device, &volumeAddress, 0, nil, &volumeSize, &volume) == noErr else { return }

        var muted = UInt32(0)
        var mutedSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddress = Self.muteAddress
        _ = AudioObjectGetPropertyData(device, &muteAddress, 0, nil, &mutedSize, &muted)

        continuation.yield(VolumeLevel(value: Double(volume), isMuted: muted != 0))
    }
}
