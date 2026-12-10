// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RotorPalCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "RotorPalCore", targets: ["RotorPalCore"])],
    targets: [
        .target(name: "RotorPalCore"),
        .testTarget(name: "RotorPalCoreTests", dependencies: ["RotorPalCore"]),
    ]
)
