// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DeskWeb",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "DeskWebCore"),
        .executableTarget(name: "DeskWeb", dependencies: ["DeskWebCore"]),
        .testTarget(name: "DeskWebCoreTests", dependencies: ["DeskWebCore"]),
    ]
)
