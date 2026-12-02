// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "InkstoneKit",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "InkstoneKit", targets: ["InkstoneKit"]),
    ],
    targets: [
        .target(name: "InkstoneKit"),
        .testTarget(name: "InkstoneKitTests", dependencies: ["InkstoneKit"]),
    ]
)
