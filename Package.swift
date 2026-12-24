// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Prunebit",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: finding worktrees, deciding what is safe to remove, removing it.
        .target(name: "PrunebitCore"),
        // The window app (SwiftUI).
        .executableTarget(name: "Prunebit", dependencies: ["PrunebitCore"]),
        .testTarget(name: "PrunebitCoreTests", dependencies: ["PrunebitCore"]),
    ]
)
