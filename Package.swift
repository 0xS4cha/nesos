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
    .target(
        name: "Feature\(name)",
        dependencies: ["NesosKit", "NesosSystem"],
        path: "Sources/Features/\(name)",
        swiftSettings: strictSwift
    )
}

let features: [String] = [
    
]

let package = Package(
    name: "Nesos",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Nesos", targets: ["NesosApp"]),
    ],
    targets: [
        .target(name: "NesosKit", swiftSettings: strictSwift),

        .target(name: "NesosSystem", swiftSettings: strictSwift),

        .target(name: "NesosUI", dependencies: ["NesosKit"], swiftSettings: strictSwift),

        .executableTarget(
            name: "NesosApp",
            dependencies: ["NesosKit", "NesosUI"] + features.map { .target(name: "Feature\($0)") },
            exclude: ["Info.plist", "Resources"],
            swiftSettings: strictSwift,
            linkerSettings: [.unsafeFlags([
                "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist",
                "-Xlinker", "\(Context.packageDirectory)/Sources/NesosApp/Info.plist",
            ])]
        ),

        .testTarget(name: "NesosKitTests", dependencies: ["NesosKit"], swiftSettings: strictSwift),
    ] + features.map(feature)
)
