// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ActivitySample",
    platforms: [.macOS(.v14)],
    dependencies: [
        // In your own project, use the repository URL instead.
        .package(path: "../../Packages/MantleSDK"),
    ],
    targets: [
        .executableTarget(
            name: "ActivitySample",
            dependencies: [.product(name: "MantleSDK", package: "MantleSDK")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
