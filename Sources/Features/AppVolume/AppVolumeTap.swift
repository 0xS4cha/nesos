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

    private static func render(input: UnsafePointer<AudioBufferList>, output: UnsafeMutablePointer<AudioBufferList>, gain: Float) {
        let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        let outputs = UnsafeMutableAudioBufferListPointer(output)
        var gain = gain
        for index in 0..<outputs.count {
            let destination = outputs[index]
            guard let target = destination.mData?.assumingMemoryBound(to: Float.self) else { continue }
            let capacity = Int(destination.mDataByteSize) / MemoryLayout<Float>.size
            var written = 0
            if index < inputs.count, let source = inputs[index].mData?.assumingMemoryBound(to: Float.self) {
                written = min(capacity, Int(inputs[index].mDataByteSize) / MemoryLayout<Float>.size)
                vDSP_vsmul(source, 1, &gain, target, 1, vDSP_Length(written))
            }
            if written < capacity {
                (target + written).update(repeating: 0, count: capacity - written)
            }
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
