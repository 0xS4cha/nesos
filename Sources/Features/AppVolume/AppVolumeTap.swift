import Accelerate
import CoreAudio
import Foundation
import os

nonisolated final class Gain: @unchecked Sendable {
    private let storage = UnsafeMutablePointer<Float>.allocate(capacity: 1)

    init(_ value: Float) { storage.initialize(to: value) }
    deinit { storage.deallocate() }

    var value: Float {
        get { storage.pointee }
        set { storage.pointee = newValue }
    }
}

@available(macOS 14.2, *)
nonisolated final class AppVolumeTap: @unchecked Sendable {
    enum Failure: Error {
        case tap(OSStatus)
        case aggregate(OSStatus)
        case ioProc(OSStatus)
    }

    let processes: [AudioObjectID]
    let outputUID: String
    let gain: Gain
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var ioProc: AudioDeviceIOProcID?
    private static let logger = Logger(subsystem: "app.nesos", category: "appVolume")

    init(processes: [AudioObjectID], outputUID: String, volume: Float) throws {
        self.processes = processes
        self.outputUID = outputUID
        self.gain = Gain(volume)

        let description = CATapDescription(stereoMixdownOfProcesses: processes)
        description.uuid = UUID()
        description.muteBehavior = .mutedWhenTapped
        description.isPrivate = true
        var status = AudioHardwareCreateProcessTap(description, &tap)
        guard status == noErr else { throw Failure.tap(status) }

        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Nesos App Volume",
            kAudioAggregateDeviceUIDKey: "app.nesos.volume.\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: description.uuid.uuidString,
            ]],
        ]
        status = AudioHardwareCreateAggregateDevice(settings as CFDictionary, &aggregate)
        guard status == noErr else {
            invalidate()
            throw Failure.aggregate(status)
        }

        let gain = self.gain
        status = AudioDeviceCreateIOProcIDWithBlock(&ioProc, aggregate, nil) { _, input, _, output, _ in
            Self.render(input: input, output: output, gain: gain.value)
        }
        guard status == noErr, let ioProc else {
            invalidate()
            throw Failure.ioProc(status)
        }
        status = AudioDeviceStart(aggregate, ioProc)
        guard status == noErr else {
            invalidate()
            throw Failure.ioProc(status)
        }
    }

    /// Runs on the audio thread: nothing here may allocate or wait.
    static func render(input: UnsafePointer<AudioBufferList>, output: UnsafeMutablePointer<AudioBufferList>, gain: Float) {
        for buffer in UnsafeMutableAudioBufferListPointer(output) {
            if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
        }
        // The microphone of a headset comes in too, before the tap.
        guard let app = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)).last,
              let speakers = UnsafeMutableAudioBufferListPointer(output).first,
              let source = app.mData?.assumingMemoryBound(to: Float.self),
              let target = speakers.mData?.assumingMemoryBound(to: Float.self),
              app.mNumberChannels > 0, speakers.mNumberChannels > 0 else { return }
        let from = Int(app.mNumberChannels), to = Int(speakers.mNumberChannels)
        let size = MemoryLayout<Float>.size
        let frames = vDSP_Length(min(Int(app.mDataByteSize) / (size * from), Int(speakers.mDataByteSize) / (size * to)))
        if to == 1 {
            var share = gain / Float(from)
            for channel in 0..<from { vDSP_vsma(source + channel, from, &share, target, 1, target, 1, frames) }
        } else {
            var gain = gain
            for channel in 0..<min(from, to) { vDSP_vsmul(source + channel, from, &gain, target + channel, to, frames) }
        }
    }

    func invalidate() {
        if aggregate != kAudioObjectUnknown {
            if let ioProc {
                AudioDeviceStop(aggregate, ioProc)
                AudioDeviceDestroyIOProcID(aggregate, ioProc)
            }
            AudioHardwareDestroyAggregateDevice(aggregate)
            aggregate = AudioObjectID(kAudioObjectUnknown)
        }
        ioProc = nil
        if tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
            tap = AudioObjectID(kAudioObjectUnknown)
        }
    }

    deinit { invalidate() }
}
