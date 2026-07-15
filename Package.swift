// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Pood",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PoodKit"),
        .executableTarget(name: "Pood", dependencies: ["PoodKit"]),
        .testTarget(name: "PoodTests", dependencies: ["PoodKit"]),
    ]
)
