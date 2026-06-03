// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Nwaboi",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "NwaboiCore", targets: ["NwaboiCore"]),
        .executable(name: "Nwaboi", targets: ["Nwaboi"]),
        .executable(name: "NwaboiPluginRunner", targets: ["NwaboiPluginRunner"])
    ],
    targets: [
        .target(
            name: "NwaboiCore",
            path: "Sources/NwaboiCore"
        ),
        .executableTarget(
            name: "Nwaboi",
            dependencies: ["NwaboiCore"],
            path: "Sources/Nwaboi",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("Security"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Vision")
            ]
        ),
        .executableTarget(
            name: "NwaboiPluginRunner",
            dependencies: ["NwaboiCore"],
            path: "Sources/NwaboiPluginRunner"
        ),
        .testTarget(
            name: "NwaboiCoreTests",
            dependencies: ["NwaboiCore"],
            path: "Tests/NwaboiCoreTests"
        )
    ]
)
