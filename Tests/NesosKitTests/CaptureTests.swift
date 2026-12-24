import CoreGraphics
@testable import NesosSystem
import Testing

struct CaptureTests {
    private func process(_ id: String?, input: Bool, devices: [UInt32] = []) -> AudioProcess {
        AudioProcess(objectID: 1, pid: 2, responsiblePID: 2, bundleID: id, isRunningInput: input, isRunningOutput: !input, inputDevices: devices)
    }

    /// Measured on macOS 27: the sound of a screenshot makes Siri's service run an input without a device.
    @Test func aSoundIsNotAMicrophone() {
        #expect(!process("systemsoundserverd", input: false).isListening)
        #expect(!process("com.apple.CoreSpeech", input: true).isListening)
        #expect(process("com.apple.CoreSpeech", input: true, devices: [70]).isListening)
        #expect(process("com.hnc.Discord", input: true, devices: [70]).isListening)
        #expect(process(nil, input: true).isListening)
    }

    @Test func pressesTheShortcutOfMacOSToStopARecording() {
        let keys = ScreenRecorder.stopKeys()
        #expect(keys.map(\.type) == [.keyDown, .keyUp])
        #expect(keys.allSatisfy { $0.getIntegerValueField(.keyboardEventKeycode) == 53 })
        #expect(keys.allSatisfy { $0.flags.isSuperset(of: [.maskCommand, .maskControl]) && !$0.flags.contains(.maskShift) })
    }
}
