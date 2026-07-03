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
    ],
    targets: [
        .target(name: "YappingCore"),
        .testTarget(name: "YappingCoreTests", dependencies: ["YappingCore"]),
    ]
)
