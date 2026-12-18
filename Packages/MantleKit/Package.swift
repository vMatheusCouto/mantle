// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MantleKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "MantleCore", targets: ["MantleCore"]),
        .library(name: "MantleDesign", targets: ["MantleDesign"]),
        .library(name: "MantleWindow", targets: ["MantleWindow"]),
        .library(name: "MantleFeatures", targets: ["TimerFeature"]),
    ],
    targets: [
        .target(name: "MantleCore"),
        .target(name: "MantleDesign", dependencies: ["MantleCore"]),
        .target(name: "MantleWindow", dependencies: ["MantleCore", "MantleDesign"]),
        .target(name: "TimerFeature", dependencies: ["MantleCore", "MantleDesign"]),
        .testTarget(name: "MantleCoreTests", dependencies: ["MantleCore"]),
        .testTarget(name: "MantleWindowTests", dependencies: ["MantleWindow"]),
        .testTarget(name: "TimerFeatureTests", dependencies: ["TimerFeature"]),
    ],
    swiftLanguageModes: [.v6]
)
