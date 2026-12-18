// swift-tools-version: 6.2
import PackageDescription

// Lets other projects add MantleSDK by URL. The app uses the packages in
// Packages/ directly.
let package = Package(
    name: "mantle",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MantleSDK", targets: ["MantleSDK"]),
    ],
    targets: [
        .target(name: "MantleSDK", path: "Packages/MantleSDK/Sources/MantleSDK"),
    ],
    swiftLanguageModes: [.v6]
)
