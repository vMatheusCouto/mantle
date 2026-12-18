// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MantleKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "MantleCore", targets: ["MantleCore"]),
        .library(name: "MantleDesign", targets: ["MantleDesign"]),
        .library(name: "MantleWindow", targets: ["MantleWindow"]),
        .library(name: "MantleFeatures", targets: ["TimerFeature", "ShelfFeature", "ClipboardFeature", "StatusFeature", "CalendarFeature", "MediaFeature"]),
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
        .testTarget(name: "MantleCoreTests", dependencies: ["MantleCore"]),
        .testTarget(name: "MantleWindowTests", dependencies: ["MantleWindow", "TimerFeature", "ShelfFeature", "ClipboardFeature", "StatusFeature", "MediaFeature"]),
        .testTarget(name: "TimerFeatureTests", dependencies: ["TimerFeature"]),
        .testTarget(name: "ShelfFeatureTests", dependencies: ["ShelfFeature"]),
        .testTarget(name: "ClipboardFeatureTests", dependencies: ["ClipboardFeature"]),
        .testTarget(name: "StatusFeatureTests", dependencies: ["StatusFeature"]),
        .testTarget(name: "CalendarFeatureTests", dependencies: ["CalendarFeature"]),
        .testTarget(name: "MediaFeatureTests", dependencies: ["MediaFeature"]),
    ],
    swiftLanguageModes: [.v6]
)
