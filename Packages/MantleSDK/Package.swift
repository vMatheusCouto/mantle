// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MantleSDK",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MantleSDK", targets: ["MantleSDK"]),
    ],
    targets: [
        .target(name: "MantleSDK"),
        .testTarget(name: "MantleSDKTests", dependencies: ["MantleSDK"]),
    ],
    swiftLanguageModes: [.v6]
)
