// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DroidBat",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "DroidBatCore"),
        .executableTarget(name: "DroidBat", dependencies: ["DroidBatCore"]),
        .testTarget(name: "DroidBatCoreTests", dependencies: ["DroidBatCore"]),
    ]
)
