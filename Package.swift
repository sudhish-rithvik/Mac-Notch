// swift-tools-version: 6.2
import PackageDescription

let swiftSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("ExistentialAny"),
]

let package = Package(
    name: "NotchIsland",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "NotchIsland", targets: ["NotchIsland"]),
    ],
    targets: [
        .target(
            name: "NotchIslandKit",
            swiftSettings: swiftSettings,
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("Accelerate"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("QuickLookThumbnailing"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Quartz"),
                .linkedFramework("ScreenCaptureKit"),
            ]
        ),
        .executableTarget(
            name: "NotchIsland",
            dependencies: ["NotchIslandKit"],
            swiftSettings: swiftSettings
        ),
        // What Claude Code's hooks run (Live Activities ▸ Coding Agents): small, no frameworks, in the bundle's Helpers.
        .executableTarget(
            name: "NotchIslandAgentHook",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "NotchIslandKitTests",
            dependencies: ["NotchIslandKit", "NotchIslandAgentHook"],
            swiftSettings: swiftSettings
        ),
    ]
)
