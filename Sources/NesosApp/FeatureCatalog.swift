import FeatureBattery
import FeatureBluetooth
import FeatureBrightness
import FeatureCalendar
import FeatureDrives
import FeatureFocus
import FeatureMediaKeys
import FeatureNetwork
import FeatureNowPlaying
import FeatureScreenRecording
import FeatureShelf
import FeatureTimer
import FeatureTransfers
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
            BluetoothFeature(),
            NetworkFeature(),
            TransfersFeature(),
            ShelfFeature(),
            CalendarFeature(),
            FocusFeature(),
            ScreenRecordingFeature(),
            DrivesFeature(),
            TimerFeature(),
        ]
    }
}
