import AVKit
import AppKit
import NesosKit
import SwiftUI

struct Artwork: View {
    let model: NowPlayingModel
    let size: CGFloat

    var body: some View {
        ArtworkImage(model: model)
            .frame(width: size, height: size)
    }
}

/// The artwork in the closed island, with how far the track is around it.
struct RingedArtwork: View {
    let model: NowPlayingModel
    let tint: Color

    var body: some View {
        if model.duration > 0 {
            Artwork(model: model, size: 17).islandHero("player.artwork")
                .frame(width: 24, height: 24)
                .background { ProgressOutline(progress, tint: tint, lineWidth: 1.75, cornerRadius: 7) }
        } else {
            Artwork(model: model, size: 22).islandHero("player.artwork")
        }
    }

    private var progress: ProgressOutline.Progress {
        let done = min(max(model.anchorElapsed / model.duration, 0), 1)
        guard model.isPlaying else { return .level(done) }
        return .moving(from: done, to: 1, start: model.anchorDate, end: model.anchorDate.addingTimeInterval(model.duration * (1 - done)))
    }
}

struct LockPlayer: View {
    let model: NowPlayingModel
    let tint: Color
    let send: (MediaCommand) -> Void

    var body: some View {
        HStack(spacing: 14) {
            Artwork(model: model, size: 68)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: model.title ?? "").font(.system(size: 15, weight: .semibold))
                Text(verbatim: model.artist ?? "").font(.system(size: 13)).foregroundStyle(.ink(.soft))
                if model.duration > 0 {
                    TimelineView(.animation(minimumInterval: 1, paused: !model.isPlaying)) { timeline in
                        LevelGauge(value: model.elapsed(at: timeline.date) / model.duration, tint: .white)
                    }
                    .frame(height: 4).clipShape(.capsule)
                    .padding(.top, 8)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            TransportControls(model: model, send: send, size: 15)
        }
    }
}

/// The artwork at whatever size it is given.
struct ArtworkImage: View {
    let model: NowPlayingModel

    var body: some View {
        GeometryReader { proxy in
            face(size: proxy.size.width)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipShape(.rect(cornerRadius: proxy.size.width * 0.24, style: .continuous))
        }
        .animation(.smooth, value: model.artwork)
    }

    private func face(size: CGFloat) -> some View {
        Group {
            if let artwork = model.artwork {
                Image(nsImage: artwork).resizable().scaledToFill()
            } else if let icon = model.appIcon {
                Image(nsImage: icon).resizable().scaledToFit()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.surface(.control))
            }
        }
    }
}

struct Equalizer: View {
    let isPlaying: Bool
    let tint: Color
    var height: CGFloat = 16

    private static let width: CGFloat = 25
    private static let speeds: [Double] = [7, 5, 9, 6, 4]
    private static let phases: [Double] = [0, 1.7, 0.6, 2.4, 1.1]
    /// Every bar is back where it started after this long.
    private static let period = 4 * Double.pi

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Key: Hashable {
        let isPlaying: Bool
        let isStill: Bool
        let tint: Color
    }

    var body: some View {
        LayerMotion(key: Key(isPlaying: isPlaying, isStill: reduceMotion, tint: tint)) { [isPlaying, reduceMotion, tint] size in
            (0..<5).map { index in
                let bar = CALayer()
                bar.position = CGPoint(x: 1.5 + CGFloat(index) * 5.5, y: size.height / 2)
                bar.bounds = CGRect(x: 0, y: 0, width: 3, height: 3)
                bar.cornerRadius = 1.5
                bar.backgroundColor = NSColor(tint).cgColor
                if isPlaying, reduceMotion {
                    bar.bounds.size.height = Self.barHeight(index, 0.4, in: size.height)
                } else if isPlaying {
                    bar.add(.loop("bounds.size.height", period: Self.period, frames: 150) {
                        Self.barHeight(index, $0, in: size.height)
                    }, forKey: "beat")
                }
                return bar
            }
        }
        .frame(width: Self.width, height: height)
    }

    private static func barHeight(_ index: Int, _ time: Double, in height: CGFloat) -> CGFloat {
        let wave = sin(time * speeds[index] + phases[index]) * 0.6
            + sin(time * speeds[(index + 2) % 5] * 0.5) * 0.4
        return 4 + (wave + 1) / 2 * (height - 4)
    }
}

/// Follows the player by itself: an activity draws its closed island once, when it is presented.
struct PlayerBars: View {
    let model: NowPlayingModel
    let tint: Color

    var body: some View { Equalizer(isPlaying: model.isPlaying, tint: tint) }
}

struct Timeline: View {
    let model: NowPlayingModel
    let tint: Color
    let seek: (Double) -> Void

    @State private var scrub: Double?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !model.isPlaying)) { timeline in
            let elapsed = scrub ?? model.elapsed(at: timeline.date)
            let fraction = model.duration > 0 ? elapsed / model.duration : 0
            HStack(spacing: 10) {
                Text(format(elapsed)).fixedSize().frame(minWidth: 40, alignment: .leading)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.surface(.raised))
                        Capsule().fill(tint).frame(width: proxy.size.width * min(max(fraction, 0), 1))
                    }
                    .frame(height: scrub == nil ? 6 : 9)
                    .frame(maxHeight: .infinity)
                    .overlay(alignment: .topLeading) {
                        if let companion = model.companion {
                            CompanionSitter(companion: companion, isAsleep: !model.isPlaying)
                                .offset(
                                    x: min(max(proxy.size.width * fraction, 10), proxy.size.width - 8) - CompanionSitter.size.width / 2,
                                    y: 4.5 - CompanionSitter.size.height
                                )
                        }
                    }
                    .contentShape(.rect)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                scrub = position(value.location.x, width: proxy.size.width)
                            }
                            .onEnded { value in
                                let target = position(value.location.x, width: proxy.size.width)
                                scrub = nil
                                model.setElapsed(target)
                                seek(target)
                            }
                    )
                }
                .frame(height: 14)
                Text(format(model.duration)).fixedSize().frame(minWidth: 40, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .animation(.snappy(duration: 0.2), value: scrub == nil)
        }
    }

    private func position(_ x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        return min(max(Double(x / width), 0), 1) * model.duration
    }

    private func format(_ seconds: Double) -> String {
        Duration.seconds(max(seconds, 0)).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}

struct TransportControls: View {
    let model: NowPlayingModel
    let send: (MediaCommand) -> Void
    var size: CGFloat = 22

    var body: some View {
        HStack(spacing: size * 1.1) {
            button("backward.fill", .previousTrack)
            button(model.isPlaying ? "pause.fill" : "play.fill", .togglePlayPause)
                .font(.system(size: size * 1.35))
                .contentTransition(.symbolEffect(.replace))
            button("forward.fill", .nextTrack)
        }
        .font(.system(size: size))
    }

    private func button(_ symbol: String, _ command: MediaCommand) -> some View {
        Button {
            send(command)
        } label: {
            Image(systemName: symbol)
                .frame(width: size * 1.6, height: size * 1.6)
                .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct OutputPicker: NSViewRepresentable {
    func makeNSView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.isRoutePickerButtonBordered = false
        picker.setRoutePickerButtonColor(.secondaryLabelColor, for: .normal)
        picker.setRoutePickerButtonColor(.white, for: .normalHighlighted)
        return picker
    }

    func updateNSView(_ nsView: AVRoutePickerView, context: Context) {}
}

struct PlayerView: View {
    let model: NowPlayingModel
    let tint: Color
    let send: (MediaCommand) -> Void
    let seek: (Double) -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Button(action: model.openSourceApp) {
                    Artwork(model: model, size: 56).islandHero("player.artwork")
                }
                .buttonStyle(PressableStyle())
                .help("Open the app that is playing")
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.title ?? "")
                        .font(.system(size: 16, weight: .semibold))
                    LyricOrArtist(model: model, tint: tint)
                        .font(.system(size: 14))
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                if model.sourceBundleID == MusicLibrary.bundleID {
                    LibraryButtons(trackKey: model.trackKey, tint: tint)
                }
                Equalizer(isPlaying: model.isPlaying, tint: tint, height: 22).islandHero("player.bars")
            }
            Timeline(model: model, tint: tint, seek: seek)
            HStack {
                OutputPicker().frame(width: 28, height: 28)
                Spacer()
                TransportControls(model: model, send: send)
                Spacer()
                Button(action: model.openSourceApp) {
                    Group {
                        if let icon = model.appIcon {
                            Image(nsImage: icon).resizable().scaledToFit()
                        } else {
                            Image(systemName: "arrow.up.forward.app")
                        }
                    }
                    .frame(width: 24, height: 24)
                }
                .buttonStyle(PressableStyle())
                .frame(width: 28, height: 28)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

struct LyricOrArtist: View {
    let model: NowPlayingModel
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: model.lyrics.isEmpty || !model.isPlaying)) { timeline in
            let lyric = model.lyric(at: timeline.date)
            Group {
                if let lyric {
                    Text(lyric).foregroundStyle(tint)
                } else {
                    Text(model.artist ?? "").foregroundStyle(.secondary)
                }
            }
            .id(lyric ?? model.artist)
            .transition(reduceMotion ? .opacity : .push(from: .bottom).combined(with: .opacity))
            .animation(.smooth(duration: 0.35), value: lyric)
        }
    }
}

private struct LibraryButtons: View {
    let trackKey: String?
    let tint: Color

    @State private var isFavorite = false
    @State private var playlists: [String] = []
    @State private var added: String?

    var body: some View {
        HStack(spacing: 10) {
            Button {
                let favorite = !isFavorite
                isFavorite = favorite
                Feedback.play(.tick)
                Task {
                    if await !MusicLibrary.setFavorite(favorite) { isFavorite = !favorite }
                }
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .foregroundStyle(isFavorite ? tint : .secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PressableStyle())
            .help(isFavorite ? "Remove from Favourites" : "Add to Favourites")

            Menu {
                if playlists.isEmpty {
                    Text("No playlist")
                }
                ForEach(playlists, id: \.self) { name in
                    Button(name) {
                        Task {
                            if await MusicLibrary.add(toPlaylist: name) {
                                added = name
                                Feedback.play(.tick)
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: added == nil ? "text.badge.plus" : "checkmark")
                    .foregroundStyle(added == nil ? Color.secondary : tint)
            }
            .menuStyle(.button)
            .buttonStyle(PressableStyle())
            .menuIndicator(.hidden)
            .fixedSize()
            .help(added.map { String(localized: "Added to \($0)") } ?? String(localized: "Add to a playlist"))
        }
        .font(.system(size: 15, weight: .semibold))
        .task(id: trackKey) {
            added = nil
            isFavorite = await MusicLibrary.isFavorite() ?? false
            playlists = await MusicLibrary.playlists()
        }
    }
}

struct TrackLine: View {
    let model: NowPlayingModel

    var body: some View {
        Text(verbatim: [model.title, model.artist].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " — "))
    }
}

struct PlayerTile: View {
    let model: NowPlayingModel
    let size: HomeTile.Size
    let send: (MediaCommand) -> Void

    var body: some View {
        if model.hasTrack, size == .full {
            HStack(spacing: 12) {
                Button(action: model.openSourceApp) { ArtworkImage(model: model).aspectRatio(1, contentMode: .fit) }
                    .buttonStyle(PressStyle())
                    .help("Open the app that is playing")
                names.lineLimit(1)
                TransportControls(model: model, send: send, size: 16)
            }
            .padding(8)
            .padding(.trailing, 6)
            .frame(maxHeight: .infinity)
        } else if model.hasTrack {
            Button {
                Feedback.play(.tick)
                send(.togglePlayPause)
            } label: {
                HStack(spacing: 10) {
                    ArtworkImage(model: model)
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                                .contentTransition(.symbolEffect(.replace))
                                .font(.system(size: 13))
                                .frame(width: 28, height: 28)
                                .background(.black.opacity(0.55), in: .circle)
                        }
                    if size == .wide { names }
                }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            .help(model.isPlaying ? "Pause" : "Play")
        } else {
            TileFace(systemImage: "music.note", tint: .pink, title: Text("Music")) {
                Text("Not playing").font(.system(size: 13, weight: .medium)).foregroundStyle(.ink(.quiet))
            }
        }
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: model.title ?? "").font(.system(size: 13, weight: .semibold)).lineLimit(2)
            Text(verbatim: model.artist ?? "").font(.system(size: 11)).foregroundStyle(.ink(.soft)).lineLimit(1)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
