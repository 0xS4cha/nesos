import FeatureAppVolume
import FeatureBattery
import FeatureBluetooth
import FeatureBrightness
import FeatureCalendar
import FeatureCalls
import FeatureAgents
import FeatureClipboard
import FeatureCompanion
import FeatureDrives
import FeatureFocus
import FeatureGitHub
import FeatureLocalAPI
import FeatureLockScreen
import FeatureMediaKeys
import FeatureMessages
import FeatureMirror
import FeatureNetwork
import FeatureNowPlaying
import FeaturePrivacy
import FeatureScreenRecording
import FeatureScreenshots
import FeatureShelf
import FeatureStats
import FeatureTeleprompter
import FeatureTimer
import FeatureToolbox
import FeatureTransfers
import FeatureUpdates
import FeatureVolume
import FeatureWidgets
import NesosKit

enum FeatureCatalog {
    static func makeAll() -> [any IslandFeature] {
        [
            NowPlayingFeature(),
            CallsFeature(),
            TeleprompterFeature(),
            MirrorFeature(),
            PrivacyFeature(),
            MessagesFeature(),
            VolumeFeature(),
            AppVolumeFeature(),
            BrightnessFeature(),
            MediaKeysFeature(),
            BatteryFeature(),
            StatsFeature(),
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
            ToolboxFeature(),
            AgentFeature.claudeCode(),
            AgentFeature.codex(),
            GitHubFeature(),
            WidgetsFeature(),
            CompanionFeature(),
            LocalAPIFeature(),
            UpdatesFeature(),
        ]
    }
}
