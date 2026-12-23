import CoreAudio
@testable import FeatureAppVolume
import Testing

struct AppVolumeTests {
    /// Plays interleaved samples through the tap, and gives what each output stream gets.
    @available(macOS 14.2, *)
    private func render(_ inputs: [(channels: Int, samples: [Float])], to outputs: [Int], frames: Int, gain: Float) -> [[Float]] {
        func list(_ buffers: [(channels: Int, samples: [Float])]) -> UnsafeMutableAudioBufferListPointer {
            let list = AudioBufferList.allocate(maximumBuffers: buffers.count)
            for (index, buffer) in buffers.enumerated() {
                let data = UnsafeMutablePointer<Float>.allocate(capacity: buffer.samples.count)
                data.initialize(from: buffer.samples, count: buffer.samples.count)
                list[index] = AudioBuffer(
                    mNumberChannels: UInt32(buffer.channels),
                    mDataByteSize: UInt32(buffer.samples.count * MemoryLayout<Float>.size),
                    mData: data
                )
            }
            return list
        }
        let input = list(inputs)
        // Anything left as it was would be noise in the speakers.
        let output = list(outputs.map { ($0, Array(repeating: 9, count: $0 * frames)) })
        defer {
            for buffers in [input, output] {
                buffers.forEach { $0.mData?.deallocate() }
                free(buffers.unsafeMutablePointer)
            }
        }
        AppVolumeTap.render(input: input.unsafePointer, output: output.unsafeMutablePointer, gain: gain)
        return output.map { buffer in
            let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
            return Array(UnsafeBufferPointer(start: buffer.mData?.assumingMemoryBound(to: Float.self), count: count))
        }
    }

    @available(macOS 14.2, *)
    @Test func scalesTheSoundOfTheApp() {
        #expect(render([(2, [0.2, 0.4, 0.6, 0.8])], to: [2], frames: 2, gain: 0.5) == [[0.1, 0.2, 0.3, 0.4]])
    }

    @available(macOS 14.2, *)
    @Test func playsTheAppAndNotTheMicrophoneOfAHeadset() {
        let microphone: (Int, [Float]) = (1, [0.7, 0.7]), app: (Int, [Float]) = (2, [0.2, 0.4, 0.6, 0.8])
        #expect(render([microphone, app], to: [2], frames: 2, gain: 1) == [[0.2, 0.4, 0.6, 0.8]])
    }

    @available(macOS 14.2, *)
    @Test func fitsOutputsThatAreNotStereo() {
        let app: (Int, [Float]) = (2, [0.25, 0.75, 0.5, 1])
        #expect(render([app], to: [4], frames: 2, gain: 1) == [[0.25, 0.75, 0, 0, 0.5, 1, 0, 0]])
        #expect(render([app], to: [1], frames: 2, gain: 1) == [[0.5, 0.75]], "both sides in a mono speaker")
        #expect(render([app], to: [2, 2], frames: 2, gain: 1) == [[0.25, 0.75, 0.5, 1], [0, 0, 0, 0]])
        #expect(render([(2, [])], to: [2], frames: 2, gain: 1) == [[0, 0, 0, 0]])
    }
}
