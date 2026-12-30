// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UpdateCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "UpdateCore", targets: ["UpdateCore"]),
        .executable(name: "appscan", targets: ["appscan"]),
    ],
    targets: [
        .target(name: "UpdateCore", resources: [.process("Resources")]),
        .executableTarget(name: "appscan", dependencies: ["UpdateCore"]),
        .testTarget(name: "UpdateCoreTests", dependencies: ["UpdateCore"]),
    ]
)
