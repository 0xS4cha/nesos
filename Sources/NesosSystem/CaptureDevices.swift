import AppKit
import CoreAudio
import CoreMediaIO

nonisolated public struct AudioProcess: Hashable, Sendable {
    public let objectID: AudioObjectID
    public let pid: pid_t
    public let responsiblePID: pid_t
    public let bundleID: String?
    public let isRunningInput: Bool
    public let isRunningOutput: Bool
    /// The devices it listens to, none when it only follows what the Mac plays.
    public let inputDevices: [AudioObjectID]

    /// Siri's service says it runs an input each time the Mac plays a sound, with no device behind it.
    public var isListening: Bool { isRunningInput && !(bundleID == "com.apple.CoreSpeech" && inputDevices.isEmpty) }

    @MainActor
    public var application: NSRunningApplication? {
        NSRunningApplication(processIdentifier: pid)
    }
}

nonisolated public enum CaptureDevices {
    static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func objects(
        _ selector: AudioObjectPropertySelector, of object: AudioObjectID = AudioObjectID(kAudioObjectSystemObject),
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> [AudioObjectID] {
        var address = address(selector, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &objects) == noErr else { return [] }
        return objects
    }

    static func value<T: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, of object: AudioObjectID, default fallback: T) -> T {
        var address = address(selector)
        var result = fallback
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &result) == noErr ? result : fallback
    }

    static func string(_ selector: AudioObjectPropertySelector, of object: AudioObjectID) -> String? {
        var address = address(selector)
        var result: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &result) == noErr else { return nil }
        return result?.takeRetainedValue() as String?
    }

    public static var microphoneInUse: Bool {
        guard hasRunningInputDevice else { return false }
        // A headset has its microphone and its speakers in one device: it runs too when it only plays a sound.
        guard #available(macOS 14.2, *) else { return true }
        return audioProcesses().contains(where: \.isListening)
    }

    private static var hasRunningInputDevice: Bool {
        objects(kAudioHardwarePropertyDevices)
            .filter { device in
                var streams = address(kAudioDevicePropertyStreams, scope: kAudioDevicePropertyScopeInput)
                var size: UInt32 = 0
                return AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &size) == noErr && size > 0
            }
            .contains { value(kAudioDevicePropertyDeviceIsRunningSomewhere, of: $0, default: UInt32(0)) != 0 }
    }

    public static var cameraInUse: Bool {
        var address = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, &size) == 0 else { return false }
        var devices = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, size, &used, &devices) == 0 else { return false }
        return devices.contains { device in
            var running = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard)
            )
            var value: UInt32 = 0
            var valueSize: UInt32 = 0
            return CMIOObjectGetPropertyData(device, &running, 0, nil, UInt32(MemoryLayout<UInt32>.size), &valueSize, &value) == 0
                && value != 0
        }
    }

    public static func audioProcesses() -> [AudioProcess] {
        guard #available(macOS 14.2, *) else { return [] }
        let own = ProcessInfo.processInfo.processIdentifier
        return objects(kAudioHardwarePropertyProcessObjectList).compactMap { object in
            let pid = value(kAudioProcessPropertyPID, of: object, default: pid_t(-1))
            guard pid > 0, pid != own else { return nil }
            return AudioProcess(
                objectID: object,
                pid: pid,
                responsiblePID: responsible(for: pid),
                bundleID: string(kAudioProcessPropertyBundleID, of: object),
                isRunningInput: value(kAudioProcessPropertyIsRunningInput, of: object, default: UInt32(0)) != 0,
                isRunningOutput: value(kAudioProcessPropertyIsRunningOutput, of: object, default: UInt32(0)) != 0,
                inputDevices: objects(kAudioProcessPropertyDevices, of: object, scope: kAudioObjectPropertyScopeInput)
            )
        }
    }

    private typealias Responsible = @convention(c) (pid_t) -> pid_t
    private static let responsibleFunction: Responsible? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        .map { unsafeBitCast($0, to: Responsible.self) }

    static func responsible(for pid: pid_t) -> pid_t {
        let owner = responsibleFunction?(pid) ?? pid
        return owner > 0 ? owner : pid
    }

    /// Where apps play. The "system" output is another setting: it is for alert sounds only.
    public static func defaultOutputDevice() -> AudioDeviceID? {
        let device = value(kAudioHardwarePropertyDefaultOutputDevice, of: AudioObjectID(kAudioObjectSystemObject), default: AudioDeviceID(0))
        return device == 0 ? nil : device
    }

    public static func uid(of device: AudioDeviceID) -> String? {
        string(kAudioDevicePropertyDeviceUID, of: device)
    }
}
