// swift-tools-version: 5.10
// KeyTick — AlpWare Studio

import PackageDescription

let package = Package(
    name: "KeyTick",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "KeyTickCore", targets: ["KeyTickCore"]),
        .executable(name: "KeyTick", targets: ["KeyTick"])
    ],
    targets: [
        .target(
            name: "KeyTickCore",
            path: "Sources/KeyTickCore",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .executableTarget(
            name: "KeyTick",
            dependencies: ["KeyTickCore"],
            path: "Sources/KeyTick",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "KeyTickTests",
            dependencies: ["KeyTickCore"],
            path: "Tests/KeyTickTests"
        )
    ]
)
