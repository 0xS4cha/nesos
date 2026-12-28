import AppKit
@preconcurrency import AVFoundation
@testable import NesosKit
@testable import NesosUI
import SwiftUI
import Testing

/// The short film about the companion, drawn by the app itself. See scripts/render-trailer.sh.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NESOS_TRAILER"] != nil))
struct TrailerTests {
    static let fps: Int32 = 30
    let output = URL(filePath: ProcessInfo.processInfo.environment["NESOS_TRAILER"] ?? "/dev/null")

    @Test func companion() async throws {
        let environment = ProcessInfo.processInfo.environment
        let isFrench = environment["NESOS_TRAILER_LANGUAGE"] == "fr"
        let isTall = environment["NESOS_TRAILER_SHAPE"] != "wide"
        let size = isTall ? CGSize(width: 540, height: 960) : CGSize(width: 960, height: 540)
        // One picture at a given second, to look at it.
        if let second = environment["NESOS_TRAILER_AT"].flatMap(Double.init) {
            return MotionArtwork.write(try picture(at: second, size: size, isFrench: isFrench), to: output)
        }
        try await film(size: size, isFrench: isFrench)
    }

    private func picture(at time: Double, size: CGSize, isFrench: Bool) throws -> CGImage {
        let renderer = ImageRenderer(content: TrailerScene(time: time, size: size, isFrench: isFrench).environment(\.colorScheme, .light))
        renderer.scale = 2
        renderer.isOpaque = true
        return try #require(renderer.cgImage)
    }

    private func film(size: CGSize, isFrench: Bool) async throws {
        try? FileManager.default.removeItem(at: output)
        let width = Int(size.width * 2), height = Int(size.height * 2)
        let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        try #require(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for index in 0..<Int32(TrailerScene.duration * Double(Self.fps)) {
            let image = try picture(at: Double(index) / Double(Self.fps), size: size, isFrench: isFrench)
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, try #require(adaptor.pixelBufferPool), &buffer)
            let page = try #require(buffer)
            CVPixelBufferLockBaseAddress(page, [])
            let context = try #require(CGContext(
                data: CVPixelBufferGetBaseAddress(page), width: width, height: height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(page),
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            CVPixelBufferUnlockBaseAddress(page, [])
            try #require(adaptor.append(page, withPresentationTime: CMTime(value: Int64(index), timescale: Self.fps)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)
    }
}

/// What the companion does, one thing at a time. Between two, it goes back in the island.
private struct TrailerScene: View {
    /// The beat of its dance: everything starts on one, and so does the music.
    static let beat = 1 / 1.9
    static let duration = at(37) + 0.2
    static func at(_ beat: Double) -> Double { 0.4 + beat * Self.beat }

    struct Part {
        let start: Double
        let mood: CompanionMood
        var gesture: CompanionGesture?
        let color: Color
        let english: String
        let french: String
    }

    static let parts = [
        Part(start: at(0), mood: .hello, color: .init(red: 0.9, green: 0.9, blue: 1), english: "Someone lives in\nyour Mac's notch.", french: "Quelqu'un vit dans\nl'encoche de ton Mac."),
        Part(start: at(6), mood: .listening, gesture: .bounce, color: .init(red: 1, green: 0.89, blue: 0.93), english: "It dances\nto your music.", french: "Il danse\nsur ta musique."),
        Part(start: at(12), mood: .eating, color: .init(red: 0.87, green: 0.94, blue: 1), english: "It eats the files\nyou drop.", french: "Il mange les fichiers\nque tu déposes."),
        Part(start: at(20), mood: .hungry, color: .init(red: 1, green: 0.93, blue: 0.85), english: "It gets hungry when\nthe battery is low.", french: "Il a faim quand\nla batterie baisse."),
        Part(start: at(26), mood: .cheering, gesture: .flip, color: .init(red: 0.88, green: 0.97, blue: 0.91), english: "It cheers when\nyour build passes.", french: "Il fait la fête quand\nton build passe."),
        Part(start: at(32), mood: .hello, gesture: .wink, color: .init(red: 0.95, green: 0.95, blue: 0.96), english: "", french: ""),
    ]
    private static let gulpAt = 5 * beat

    let time: Double
    let size: CGSize
    let isFrench: Bool

    private var isTall: Bool { size.height > size.width }
    private var index: Int { Self.parts.lastIndex { time >= $0.start - 0.25 } ?? 0 }
    private var isLast: Bool { index == Self.parts.count - 1 }

    var body: some View {
        let part = Self.parts[index], age = time - part.start
        let next = index + 1 < Self.parts.count ? Self.parts[index + 1].start : 99
        let leaving = Motion.easeInOut(Motion.progress(time, from: next - 0.55, to: next - 0.25))
        let out = Motion.spring(age, response: 0.5, damping: 0.66) * (1 - leaving)
        let near = Motion.easeInOut(Motion.progress(time, from: 0.5, to: 1.5)) - Motion.easeInOut(Motion.progress(time, from: Self.at(31), to: Self.at(33)))
        let zoom = Motion.mix(isTall ? 2.35 : 2.6, isTall ? 5.2 : 4.2, near)
        let edge = Motion.mix(isTall ? 270 : 120, isTall ? 305 : 118, near)
        let bar = Stage.geometry.notchSize
        let isGulping = part.mood == .eating && age > Self.gulpAt
        // The hops of the app are a little faster than the beat.
        // And the last wink comes sooner.
        let played = part.mood == .cheering ? age * 0.95 / 1.1 : isLast ? age + 0.7 : age
        ZStack(alignment: .topLeading) {
            background
            Canvas { context, _ in
                context.withCGContext { page in
                    page.translateBy(x: size.width / 2, y: edge)
                    page.scaleBy(x: zoom, y: zoom)
                    page.saveGState()
                    page.translateBy(x: -CompanionFigure.size.width / 2, y: -CompanionFigure.overlap)
                    CompanionSketch(
                        mood: isGulping ? .gulping : part.mood, time: max(isGulping ? age - Self.gulpAt : played, 0), now: .now, gesture: part.gesture, isPetted: false,
                        gaze: CompanionGaze(eyes: gaze(part, age)), out: out, paint: CompanionColor.violet.paint, tag: "", shape: CompanionShape(name: "Ploc")
                    ).draw(in: page)
                    page.restoreGState()
                    // The notch, up to the top of the picture.
                    let island = CGRect(x: -bar.width / 2, y: -bar.height, width: bar.width, height: bar.height)
                    page.setFillColor(.black)
                    page.addPath(IslandShape(topRadius: 0, bottomRadius: 11, isFloating: false).path(in: island).cgPath)
                    page.fill(CGRect(x: -400, y: -400, width: 800, height: 401 - bar.height))
                    page.addPath(IslandShape(topRadius: 0, bottomRadius: 11, isFloating: false).path(in: island).cgPath)
                    page.fillPath()
                }
            }
            if part.mood == .eating, !isGulping { file(age, edge: edge, zoom: zoom) }
            if isLast { end(age) } else { caption(isFrench ? part.french : part.english, age: index == 0 ? 1 : age, leaving: leaving) }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private var background: some View {
        let before = Self.parts[max(index - 1, 0)].color
        let mix = Motion.easeInOut(Motion.progress(time, from: Self.parts[index].start - 0.25, to: Self.parts[index].start + 0.25))
        return ZStack {
            before
            Self.parts[index].color.opacity(index == 0 ? 1 : mix)
        }
    }

    private func gaze(_ part: Part, _ age: Double) -> CGPoint? {
        switch part.mood {
        case .eating: Motion.mix(CGPoint(x: 1, y: 0.9), CGPoint(x: 0, y: 0.6), Motion.easeInOut(Motion.progress(age, from: 0.7, to: Self.gulpAt)))
        case .hello:
            [(0.7, CGPoint(x: -1, y: 0.1)), (1.15, CGPoint(x: 1, y: 0.1)), (1.6, CGPoint(x: 0, y: 0.1))]
                .reduce(CGPoint.zero) { Motion.mix($0, $1.1, Motion.easeInOut(Motion.progress(age, from: $1.0, to: $1.0 + 0.22))) }
        default: CGPoint(x: 0, y: 0)
        }
    }

    /// A picture dragged to its mouth.
    private func file(_ age: Double, edge: CGFloat, zoom: CGFloat) -> some View {
        let way = Motion.easeInOut(Motion.progress(age, from: 0.4, to: Self.gulpAt))
        let mouth = CGPoint(x: size.width / 2, y: edge + 29 * zoom)
        let place = Motion.mix(CGPoint(x: size.width + 60, y: edge + 75 * zoom), mouth, way)
        return Image(systemName: "photo.fill")
            .font(.system(size: 44)).foregroundStyle(.white)
            .frame(width: 84, height: 84)
            .background(Color.blue.gradient, in: .rect(cornerRadius: 18, style: .continuous))
            .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
            .rotationEffect(.degrees(12 * (1 - way)))
            .scaleEffect(1 - 0.75 * Motion.easeInOut(Motion.progress(age, from: Self.gulpAt - 0.3, to: Self.gulpAt)))
            .position(place)
    }

    private func caption(_ text: String, age: Double, leaving: Double) -> some View {
        Text(text)
            .font(.system(size: isTall ? 47 : 44, weight: .bold)).tracking(-1)
            .foregroundStyle(.black)
            .multilineTextAlignment(.center)
            .fixedSize()
            .modifier(Appear(amount: Motion.content(age) * (1 - leaving), scale: 0.94))
            .position(x: size.width / 2, y: isTall ? 700 : 425)
    }

    private func end(_ age: Double) -> some View {
        VStack(spacing: isTall ? 14 : 6) {
            Text(verbatim: "Nesos").font(.system(size: isTall ? 92 : 72, weight: .bold)).tracking(-3)
            Text(verbatim: isFrench ? "Gratuit et open source, pour Mac" : "Free and open source, for Mac").font(.system(size: isTall ? 27 : 25, weight: .medium))
            Text(verbatim: "nesos.sacha-dev.me").font(.system(size: isTall ? 27 : 25, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 24).padding(.vertical, 12)
                .background(.black, in: .capsule)
                .padding(.top, 14)
        }
        .foregroundStyle(.black)
        .modifier(Appear(amount: Motion.content(age - 0.35), scale: 0.94))
        .position(x: size.width / 2, y: isTall ? 625 : 370)
    }
}
