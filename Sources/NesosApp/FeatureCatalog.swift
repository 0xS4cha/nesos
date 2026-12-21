import FeatureNowPlaying
import NesosKit

enum FeatureCatalog {
    static func makeAll() -> [any IslandFeature] {
        [
            NowPlayingFeature(),
        ]
    }
}
