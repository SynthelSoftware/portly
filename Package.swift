// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Portly",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "PortlyCore"),
        .executableTarget(name: "Portly", dependencies: ["PortlyCore"], exclude: ["Resources"]),
        .testTarget(name: "PortlyCoreTests", dependencies: ["PortlyCore"]),
    ]
)
