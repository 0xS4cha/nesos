import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Observation
import NesosKit
import SwiftUI

@Observable
final class NowPlayingModel {
    /// While its activity is in the island.
    var isShown = false
    private(set) var title: String?
    private(set) var artist: String?
    private(set) var duration: Double = 0
    private(set) var isPlaying = false
    private(set) var artwork: NSImage?
    private(set) var appIcon: NSImage?
    private(set) var artworkColor: Color?
    var lyrics: [LyricLine] = []
    /// Sits on the progress bar.
    var companion: Companion?
    private(set) var anchorElapsed: Double = 0
    private(set) var anchorDate = Date.now

    @ObservationIgnored private var artworkSource: String?
    @ObservationIgnored private(set) var album: String?
    @ObservationIgnored private(set) var pid: Int32 = 0
    private(set) var sourceBundleID: String?

    var hasTrack: Bool { title?.isEmpty == false }

    /// The artwork of the track before, shown until this one has its own.
    @ObservationIgnored private(set) var isArtworkStale = false

    func apply(_ snapshot: NowPlayingSnapshot) {
        let isSameTrack = snapshot.title == title && snapshot.artist == artist && snapshot.pid == pid
        let date = snapshot.timestamp.map(Date.init(timeIntervalSince1970:)) ?? .now
        // Some players repeat themselves every few seconds: the ring only starts again when the position has jumped.
        let drift = (snapshot.elapsed ?? 0) + (snapshot.playing ? Date.now.timeIntervalSince(date) : 0) - elapsed(at: .now)
        if !isSameTrack || snapshot.playing != isPlaying || snapshot.duration ?? 0 != duration || abs(drift) > 0.75 {
            anchorElapsed = snapshot.elapsed ?? 0
            anchorDate = date
        }
        title = snapshot.title
        artist = snapshot.artist
        album = snapshot.album
        duration = snapshot.duration ?? 0
        isPlaying = snapshot.playing

        if let source = snapshot.artwork {
            isArtworkStale = false
            if source != artworkSource { setArtwork(source) }
        } else if !isSameTrack {
            // Players often send the artwork a moment after the rest. Without it, everything would flash white.
            isArtworkStale = artwork != nil
        }
        if snapshot.pid != pid {
            pid = snapshot.pid
            let app = NSRunningApplication(processIdentifier: pid)
            appIcon = app?.icon
            sourceBundleID = app?.bundleIdentifier
        }
    }

    /// The new track has no artwork after all.
    func dropStaleArtwork() {
        guard isArtworkStale else { return }
        isArtworkStale = false
        setArtwork(nil)
    }

    private func setArtwork(_ source: String?) {
        artworkSource = source
        artwork = source.flatMap { Data(base64Encoded: $0) }.flatMap(NSImage.init(data:))
        artworkColor = artwork.flatMap(Self.readableAverageColor)
    }

    func setPlaying(_ playing: Bool) {
        if isPlaying, !playing {
            anchorElapsed = elapsed(at: .now)
        }
        anchorDate = .now
        isPlaying = playing
    }

    func setElapsed(_ seconds: Double) {
        anchorElapsed = seconds
        anchorDate = .now
    }

    func elapsed(at date: Date) -> Double {
        guard isPlaying else { return anchorElapsed }
        return min(duration, anchorElapsed + date.timeIntervalSince(anchorDate))
    }

    var trackKey: String? {
        guard let title, let artist, !title.isEmpty else { return nil }
        return artist + "\u{1F}" + title
    }

    func lyric(at date: Date) -> String? {
        let elapsed = elapsed(at: date) + 0.25
        guard let line = lyrics.last(where: { $0.time <= elapsed }), !line.text.isEmpty else { return nil }
        return line.text
    }

    func openSourceApp() {
        NSRunningApplication(processIdentifier: pid)?.activate()
    }

    private static func readableAverageColor(of image: NSImage) -> Color? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let input = CIImage(cgImage: cgImage)
        let filter = CIFilter.areaAverage()
        filter.inputImage = input
        filter.extent = input.extent
        guard let output = filter.outputImage else { return nil }

        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(
            output, toBitmap: &pixel, rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8, colorSpace: nil
        )
        let average = NSColor(
            srgbRed: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
            blue: CGFloat(pixel[2]) / 255, alpha: 1
        )
        return Color(
            hue: average.hueComponent,
            saturation: min(average.saturationComponent * 1.3, 0.75),
            brightness: max(average.brightnessComponent, 0.85)
        )
    }
}
