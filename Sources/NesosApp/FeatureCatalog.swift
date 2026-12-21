import FeatureBattery
import FeatureBluetooth
import FeatureBrightness
import FeatureCalendar
import FeatureCalls
import FeatureClipboard
import FeatureDrives
import FeatureFocus
import FeatureLockScreen
import FeatureMediaKeys
import FeatureMessages
import FeatureNetwork
import FeatureNowPlaying
import FeatureScreenRecording
import FeatureScreenshots
import FeatureShelf
import FeatureTimer
import FeatureTransfers
import FeatureUpdates
import FeatureVolume
import NesosKit

enum FeatureCatalog {
    static func makeAll() -> [any IslandFeature] {
        [
            NowPlayingFeature(),
            CallsFeature(),
            MessagesFeature(),
            VolumeFeature(),
            BrightnessFeature(),
            MediaKeysFeature(),
            BatteryFeature(),
            BluetoothFeature(),
            NetworkFeature(),
            TransfersFeature(),
            ShelfFeature(),
            ClipboardFeature(),
            CalendarFeature(),
            FocusFeature(),
            ScreenRecordingFeature(),
            ScreenshotsFeature(),
            DrivesFeature(),
            LockScreenFeature(),
            TimerFeature(),
            UpdatesFeature(),
        ]
    }
}
