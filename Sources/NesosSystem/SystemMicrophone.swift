import CoreAudio

/// The mute switch of the input that macOS uses.
nonisolated public enum SystemMicrophone {
    public static var isMuted: Bool {
        guard let device = defaultDevice() else { return false }
        var address = muteAddress
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted) == noErr && muted != 0
    }

    /// False when this microphone has no such switch.
    @discardableResult
    public static func setMuted(_ muted: Bool) -> Bool {
        guard let device = defaultDevice() else { return false }
        var address = muteAddress
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return false }
        var value: UInt32 = muted ? 1 : 0
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    private static let muteAddress = CaptureDevices.address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeInput)

    private static func defaultDevice() -> AudioDeviceID? {
        let device = CaptureDevices.value(
            kAudioHardwarePropertyDefaultInputDevice, of: AudioObjectID(kAudioObjectSystemObject), default: AudioDeviceID(0)
        )
        return device == 0 ? nil : device
    }
}
