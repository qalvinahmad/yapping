// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "YappingCore",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
    ],
    products: [
        .library(name: "YappingCore", targets: ["YappingCore"]),
        // Microphone, Apple speech recognition, global hotkey, auto-paste.
        .library(name: "YappingPlatform", targets: ["YappingPlatform"]),
    ],
    targets: [
        .target(name: "YappingCore"),
        .target(name: "YappingPlatform", dependencies: ["YappingCore"]),
        .testTarget(name: "YappingCoreTests", dependencies: ["YappingCore"]),
        .testTarget(name: "YappingPlatformTests", dependencies: ["YappingPlatform"]),
    ]
)
