// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MantleSDK",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MantleSDK", targets: ["MantleSDK"]),
        .executable(name: "mantle", targets: ["MantleCLI"]),
    ],
    targets: [
        .target(name: "MantleSDK"),
        .executableTarget(name: "MantleCLI", dependencies: ["MantleSDK"]),
        .testTarget(name: "MantleSDKTests", dependencies: ["MantleSDK"]),
        .testTarget(name: "MantleCLITests", dependencies: ["MantleCLI"]),
    ],
    swiftLanguageModes: [.v6]
)
