// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "YabaCore",
    defaultLocalization: "ar",
    platforms: [
        .iOS(.v16)
    ],
    products: [
        .library(
            name: "YabaCore",
            targets: ["YabaCore"]
        )
    ],
    targets: [
        .target(
            name: "YabaCore",
            dependencies: [],
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "YabaCoreTests",
            dependencies: ["YabaCore"]
        )
    ]
)
