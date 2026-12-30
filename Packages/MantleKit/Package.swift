// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MantleKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "MantleCore", targets: ["MantleCore"]),
        .library(name: "MantleDesign", targets: ["MantleDesign"]),
        .library(name: "MantleWindow", targets: ["MantleWindow"]),
        .library(name: "MantleFeatures", targets: ["TimerFeature", "ShelfFeature", "ClipboardFeature", "StatusFeature", "CalendarFeature", "MediaFeature", "ActivityFeature", "LiveFeature", "SetupFeature", "UpdateFeature"]),
        .library(name: "MantleRelay", targets: ["MantleRelay"]),
    ],
    dependencies: [
        .package(path: "../MantleSDK"),
    ],
    targets: [
        .target(name: "MantleCore"),
        .target(name: "MantleDesign", dependencies: ["MantleCore"]),
        .target(name: "MantleWindow", dependencies: ["MantleCore", "MantleDesign"]),
        .target(name: "TimerFeature", dependencies: ["MantleCore", "MantleDesign"]),
        .target(name: "ShelfFeature", dependencies: ["MantleCore", "MantleDesign"]),
        .target(name: "ClipboardFeature", dependencies: ["MantleCore", "MantleDesign"]),
        .target(name: "StatusFeature", dependencies: ["MantleCore", "MantleDesign"]),
        .target(name: "CalendarFeature", dependencies: ["MantleCore", "MantleDesign"]),
        .target(name: "MediaFeature", dependencies: ["MantleCore", "MantleDesign"]),
        .target(name: "LiveFeature", dependencies: ["MantleCore", "MantleDesign"]),
        .target(name: "SetupFeature", dependencies: ["MantleCore", "MantleDesign", "MantleWindow", "MediaFeature", "TimerFeature", "CalendarFeature", "StatusFeature", "ShelfFeature"], resources: [.process("Resources")]),
        .target(name: "UpdateFeature", dependencies: ["MantleCore", "MantleDesign"]),
        .target(name: "MantleRelay", dependencies: [.product(name: "MantleSDK", package: "MantleSDK")]),
        .target(name: "ActivityFeature", dependencies: ["MantleCore", "MantleDesign", .product(name: "MantleSDK", package: "MantleSDK")]),
        .testTarget(name: "MantleCoreTests", dependencies: ["MantleCore"]),
        .testTarget(name: "MantleWindowTests", dependencies: ["MantleWindow", "TimerFeature", "ShelfFeature", "ClipboardFeature", "StatusFeature", "MediaFeature", "CalendarFeature", "ActivityFeature", "LiveFeature", "SetupFeature", "UpdateFeature", .product(name: "MantleSDK", package: "MantleSDK")]),
        .testTarget(name: "LiveFeatureTests", dependencies: ["LiveFeature"]),
        .testTarget(name: "TimerFeatureTests", dependencies: ["TimerFeature"]),
        .testTarget(name: "ShelfFeatureTests", dependencies: ["ShelfFeature"]),
        .testTarget(name: "ClipboardFeatureTests", dependencies: ["ClipboardFeature"]),
        .testTarget(name: "StatusFeatureTests", dependencies: ["StatusFeature"]),
        .testTarget(name: "CalendarFeatureTests", dependencies: ["CalendarFeature"]),
        .testTarget(name: "MediaFeatureTests", dependencies: ["MediaFeature"]),
        .testTarget(name: "MantleRelayTests", dependencies: ["MantleRelay"]),
        .testTarget(name: "ActivityFeatureTests", dependencies: ["ActivityFeature"]),
    ],
    swiftLanguageModes: [.v6]
)
