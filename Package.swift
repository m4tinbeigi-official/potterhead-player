// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "PotterheadPlayer",
    defaultLocalization: "fa",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "PotterheadCore", targets: ["PotterheadCore"]),
        .executable(name: "PotterheadPlayer", targets: ["PotterheadPlayer"])
    ],
    targets: [
        .target(
            name: "PotterheadCore",
            dependencies: [],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency=minimal")
            ]
        ),
        .executableTarget(
            name: "PotterheadPlayer",
            dependencies: ["PotterheadCore"],
            resources: [],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency=minimal")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AVKit"),
                .linkedFramework("CoreText"),
                .linkedFramework("MediaPlayer"),
                .linkedFramework("Network"),
                .linkedFramework("Security")
            ]
        ),
        .testTarget(
            name: "PotterheadCoreTests",
            dependencies: ["PotterheadCore"]
        )
    ]
)
