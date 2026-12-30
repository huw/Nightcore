// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NightcoreCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "NightcoreCore", targets: ["NightcoreCore"]),
    ],
    targets: [
        .target(name: "NightcoreCore"),
        .testTarget(name: "NightcoreCoreTests", dependencies: ["NightcoreCore"]),
    ],
    swiftLanguageModes: [.v5]
)
