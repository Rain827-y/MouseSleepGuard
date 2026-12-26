// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MouseSleepGuard",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "GuardCore"),
        .target(name: "PowerBridge"),
        .executableTarget(name: "MouseSleepGuard", dependencies: ["GuardCore", "PowerBridge"]),
        .testTarget(name: "GuardCoreTests", dependencies: ["GuardCore"])
    ]
)
