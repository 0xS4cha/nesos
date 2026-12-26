import NesosKit
import os
import SwiftUI

public final class NowPlayingFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "nowplaying",
        name: "Now Playing",
        systemImage: "music.note",
        summary: "Artwork and controls for the media playing in any app.",
        category: .media,
        tint: .pink,
        enabledByDefault: true
    )

    static let hideDelay = Setting.feature("nowplaying", "hideDelay", default: 5)
    static let showsLyrics = Setting.feature("nowplaying", "lyrics", default: true)
    static let usesArtworkColor = Setting.feature("nowplaying", "artworkColor", default: true)

    private let model = NowPlayingModel()
    private var bridge: MediaRemoteBridge?
    private var presentedTint: Color?
    private var hideTask: Task<Void, Never>?
    private var pausedTrack: String?
    private var lyricsTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var playTask: Task<Void, Never>?
    private var context: IslandContext?
    private var lyricsKey: String?
    private var lyricsCache: [String: [LyricLine]] = [:]

    public init() {}

    public func run(in context: IslandContext) async {
        model.companion = context.companion
        guard let bridge = MediaRemoteBridge.locate() else {
            context.logger.error("libNesosMediaRemoteBridge.dylib not found: run `swift build` or scripts/build-app.sh")
            return
        }
        self.bridge = bridge
        self.context = context

        for await snapshot in bridge.snapshots() {
            context.logger.debug("Now playing: \(snapshot.title ?? "-", privacy: .private), playing: \(snapshot.playing)")
            receive(snapshot, in: context)
        }
        end()
        self.bridge = nil
        self.context = nil
    }

    /// Leaves nothing behind that would keep the player out of the island next time.
    func end() {
        for task in [playTask, hideTask, artworkTask, lyricsTask] { task?.cancel() }
        hideTask = nil
        lyricsKey = nil
        presentedTint = nil
        model.isShown = false
    }

    public func makeHomeWidget() -> AnyView? {
        guard model.hasTrack else { return nil }
        return AnyView(PlayerView(model: model, tint: tint, send: send, seek: seek))
    }

    public func makeHomeTiles() -> [HomeTile] {
        [HomeTile(id: "nowplaying", title: String(localized: "Now Playing"), systemImage: "music.note") { [model, send] size in
            PlayerTile(model: model, size: size, send: send)
        }]
    }

    public var settingsTexts: [LocalizedStringResource] { ["Use the artwork's colour", "Show synced lyrics", "Keep showing after pause"] }

    public func makeSettingsView() -> AnyView? {
        AnyView(NowPlayingSettings())
    }

    func receive(_ snapshot: NowPlayingSnapshot, in context: IslandContext) {
        model.apply(snapshot)
        loadLyricsIfNeeded()
        update(context)
        dropStaleArtwork(context)
    }

    private func update(_ context: IslandContext) {
        // A player can repeat that it is paused: it leaves all the same.
        let isSamePause = hideTask != nil && !model.isPlaying && model.hasTrack && pausedTrack == model.title
        if isSamePause { return }
        hideTask?.cancel()
        hideTask = nil
        guard model.hasTrack else {
            hide(context)
            return
        }
        if model.isPlaying {
            show(context)
        } else {
            let delay = Self.hideDelay.value
            pausedTrack = model.title
            hideTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self?.hide(context)
            }
        }
    }

    private func dropStaleArtwork(_ context: IslandContext) {
        artworkTask?.cancel()
        guard model.isArtworkStale else { return }
        artworkTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self else { return }
            self.model.dropStaleArtwork()
            if self.presentedTint != nil { self.show(context) }
        }
    }

    private func loadLyricsIfNeeded() {
        let key = Self.showsLyrics.value ? model.trackKey : nil
        guard key != lyricsKey else { return }
        lyricsKey = key
        lyricsTask?.cancel()
        model.lyrics = []
        guard let key, let title = model.title, let artist = model.artist else { return }
        if let cached = lyricsCache[key] {
            model.lyrics = cached
            return
        }
        let (album, duration) = (model.album, model.duration)
        lyricsTask = Task { [weak self] in
            let lines = await LyricsService.lyrics(title: title, artist: artist, album: album, duration: duration)
            guard !Task.isCancelled, let self, self.lyricsKey == key, let lines else { return }
            if self.lyricsCache.count > 50 { self.lyricsCache.removeAll() }
            self.lyricsCache[key] = lines
            self.model.lyrics = lines
        }
    }

    private var tint: Color {
        Self.usesArtworkColor.value ? model.artworkColor ?? .white : .white
    }

    public func makeLockItems() -> [LockItem] {
        guard model.isShown, model.hasTrack else { return [] }
        return [LockItem(id: descriptor.id, rank: .music, title: String(localized: "Now Playing")) {
            Artwork(model: model, size: 34)
        } card: {
            LockPlayer(model: model, tint: tint, send: send)
        }]
    }

    private func show(_ context: IslandContext) {
        let tint = tint
        guard tint != presentedTint else { return }
        presentedTint = tint
        model.isShown = true
        context.present(IslandActivity(key: "player", priority: .low, accent: tint) { [model] in
            RingedArtwork(model: model, tint: tint)
        } trailing: { [model] in
            PlayerBars(model: model, tint: tint).islandHero("player.bars")
        } expanded: { [model, send, seek] in
            PlayerView(model: model, tint: tint, send: send, seek: seek)
        }
        .hero("player.artwork") { [model] _ in ArtworkImage(model: model) }
        .hero("player.bars") { [model] phase in
            Equalizer(isPlaying: model.isPlaying, tint: tint, height: phase.mix(16, 22))
        }
        .peek { [model] in TrackLine(model: model) }
        .mood(.listening))
    }

    private func hide(_ context: IslandContext) {
        presentedTint = nil
        model.isShown = false
        context.dismiss("player")
    }

    private func send(_ command: MediaCommand) {
        guard command == .togglePlayPause else {
            bridge?.send(command)
            return
        }
        guard let bridge else { return }
        // Shown at once, then corrected if the player did not follow.
        let playing = !model.isPlaying
        model.setPlaying(playing)
        playTask?.cancel()
        playTask = Task { [weak self] in
            let state = await bridge.setPlaying(playing)
            guard !Task.isCancelled, let self, let context = self.context else { return }
            if let state {
                if state.playing != playing { context.logger.error("The player ignored \(playing ? "play" : "pause", privacy: .public)") }
                self.receive(state, in: context)
            } else {
                self.model.setPlaying(!playing)
            }
        }
    }

    private func seek(_ seconds: Double) {
        bridge?.seek(to: seconds)
    }
}

private struct NowPlayingSettings: View {
    @AppStorage(NowPlayingFeature.hideDelay.key) private var hideDelay = NowPlayingFeature.hideDelay.defaultValue

    @AppStorage(NowPlayingFeature.usesArtworkColor.key) private var artworkColor = NowPlayingFeature.usesArtworkColor.defaultValue
    @AppStorage(NowPlayingFeature.showsLyrics.key) private var lyrics = NowPlayingFeature.showsLyrics.defaultValue

    var body: some View {
        Toggle("Use the artwork's colour", isOn: $artworkColor).findable("Use the artwork's colour")
        Toggle(isOn: $lyrics) {
            Text("Show synced lyrics")
            Text("Sends the title, artist, album and length of what plays to lrclib.net, videos in your browser included.")
        }
        .findable("Show synced lyrics")
        Picker("Keep showing after pause", selection: $hideDelay) {
            Text("Hide at once").tag(0)
            Text("5 seconds").tag(5)
            Text("30 seconds").tag(30)
            Text("5 minutes").tag(300)
        }
        .findable("Keep showing after pause")
    }
}
