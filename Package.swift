// swift-tools-version: 6.2
import PackageDescription

let strictSwift: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

func feature(_ name: String) -> Target {
    let extra: [Target.Dependency] = switch name {
    case "LocalAPI", "Agents": ["NesosAPI"]
    case "Updates": [.product(name: "Sparkle", package: "Sparkle")]
    default: []
    }
    return .target(
        name: "Feature\(name)",
        dependencies: ["NesosKit", "NesosSystem"] + extra,
        path: "Sources/Features/\(name)",
        swiftSettings: strictSwift
    )
}

let features = [
    "NowPlaying", "Volume", "Brightness", "MediaKeys", "Battery", "Bluetooth", "Network",
    "Transfers", "Shelf", "Calendar", "Focus", "ScreenRecording", "Timer", "Drives",
    "Screenshots", "LockScreen", "Clipboard", "Calls", "Messages", "Updates", "Privacy", "Toolbox", "Stats", "AppVolume", "LocalAPI", "Agents",
    "GitHub", "Widgets", "Companion", "Teleprompter", "Mirror",
]

let package = Package(
    name: "Nesos",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Nesos", targets: ["NesosApp"]),
        .executable(name: "nesos-cli", targets: ["NesosCLI"]),
        .library(name: "NesosMediaRemoteBridge", type: .dynamic, targets: ["MediaRemoteBridge"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.0"),
    ],
    targets: [
        .target(name: "NesosKit", swiftSettings: strictSwift),

        .target(name: "NesosSystem", swiftSettings: strictSwift),

        .target(name: "NesosAPI", swiftSettings: strictSwift),

        .executableTarget(name: "NesosCLI", dependencies: ["NesosAPI"], swiftSettings: strictSwift),

        .target(name: "NesosUI", dependencies: ["NesosKit", "NesosSystem"], swiftSettings: strictSwift),

        .target(
            name: "MediaRemoteBridge",
            linkerSettings: [.linkedFramework("Foundation")]
        ),

        .executableTarget(
            name: "NesosApp",
            dependencies: ["NesosKit", "NesosUI", "NesosSystem"] + features.map { .target(name: "Feature\($0)") },
            exclude: ["Info.plist", "Resources"],
            swiftSettings: strictSwift,
            linkerSettings: [.unsafeFlags([
                "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist",
                "-Xlinker", "\(Context.packageDirectory)/Sources/NesosApp/Info.plist",
                "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",
            ])]
        ),

        .testTarget(name: "NesosKitTests", dependencies: ["NesosKit", "NesosSystem", "NesosUI"], swiftSettings: strictSwift),
        .testTarget(name: "FeaturesTests", dependencies: ["FeatureNowPlaying", "FeatureClipboard", "FeatureTimer", "FeatureUpdates", "FeatureToolbox", "FeatureStats", "FeaturePrivacy", "FeatureAppVolume", "FeatureLocalAPI", "FeatureAgents", "FeatureGitHub", "FeatureWidgets", "FeatureTeleprompter", "FeatureMirror", "FeatureTransfers", "FeatureCalendar", "FeatureMessages", "FeatureCalls", "FeatureShelf", "FeatureBrightness", "FeatureMediaKeys", "NesosAPI", "NesosKit", "NesosUI", "NesosSystem"], swiftSettings: strictSwift),
    ] + features.map(feature)
)
