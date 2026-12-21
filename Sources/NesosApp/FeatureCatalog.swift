import FeatureBattery
import FeatureBrightness
import FeatureMediaKeys
import FeatureNowPlaying
import FeatureVolume
import NesosKit

enum FeatureCatalog {
    static func makeAll() -> [any IslandFeature] {
        [
            NowPlayingFeature(),
            VolumeFeature(),
            BrightnessFeature(),
            MediaKeysFeature(),
            BatteryFeature(),
        ]
    }
}
