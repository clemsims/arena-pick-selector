// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ArenaPickSelector",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ArenaPickSelector", targets: ["ArenaPickSelector"]),
        .executable(name: "ArenaPickCoreChecks", targets: ["ArenaPickCoreChecks"]),
        .library(name: "ArenaPickCore", targets: ["ArenaPickCore"]),
    ],
    targets: [
        .target(name: "ArenaPickCore"),
        .executableTarget(
            name: "ArenaPickSelector",
            dependencies: ["ArenaPickCore"]
        ),
        .executableTarget(
            name: "ArenaPickCoreChecks",
            dependencies: ["ArenaPickCore"]
        ),
    ]
)
